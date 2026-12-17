const twilio = require('twilio');
const axios = require('axios');

let twilioClient;
const isTwilioConfigured = 
  process.env.TWILIO_ACCOUNT_SID && 
  process.env.TWILIO_AUTH_TOKEN && 
  process.env.TWILIO_FROM_NUMBER;

if (isTwilioConfigured) {
  twilioClient = twilio(process.env.TWILIO_ACCOUNT_SID, process.env.TWILIO_AUTH_TOKEN);
  console.log('[SMS Gateway] Twilio SMS Client initialized.');
} else {
  console.log('[SMS Gateway] Running in GSM Gateway / Mock Mode. Outbound SMS will be routed to GSM endpoint or logged.');
}

/**
 * Send regular outbound SMS
 * @param {string} to 
 * @param {string} body 
 */
async function sendOutboundSMS(to, body) {
  try {
    if (isTwilioConfigured) {
      const response = await twilioClient.messages.create({
        body: body,
        to: to,
        from: process.env.TWILIO_FROM_NUMBER
      });
      console.log(`[Twilio] Outbound SMS sent to ${to}. SID: ${response.sid}`);
      return { success: true, sid: response.sid, provider: 'twilio' };
    } else {
      console.log(`[MOCK GSM GATEWAY] Transmitting to ${to}:\n>>> "${body}" <<<`);
      return { success: true, sid: `mock_${Date.now()}`, provider: 'mock_gsm' };
    }
  } catch (error) {
    console.error(`[SMS Gateway Error] Failed to send SMS to ${to}:`, error.message);
    return { success: false, error: error.message };
  }
}

/**
 * Transmits a reverse application-level ACK SMS payload back to the patient device or GSM Gateway
 * Format: "ACK|ID:9842|UNIT:AMB-01|ETA:10M"
 * @param {string} patientPhone - Patient phone number
 * @param {string} caseId - Alert ID (e.g. 9842)
 * @param {string} unitId - Ambulance Unit Identifier (e.g. AMB-01)
 * @param {string} eta - Estimated Arrival Time string (e.g. 10M or 10 mins)
 */
async function sendReverseAckSMS(patientPhone, caseId, unitId, eta) {
  // Normalize ETA format (e.g., 10M)
  const normalizedEta = eta.toUpperCase().endsWith('M') ? eta.toUpperCase() : `${eta}M`.replace(/\s+MINS?/i, 'M');
  const ackPayload = `ACK|ID:${caseId}|UNIT:${unitId}|ETA:${normalizedEta}`;

  console.log(`\n======================================================`);
  console.log(`[REVERSE ACK ENGINE] Generating Two-Way ACK Payload`);
  console.log(`Target Phone : ${patientPhone}`);
  console.log(`ACK Payload  : "${ackPayload}"`);
  console.log(`======================================================\n`);

  // 1. If a local GSM Gateway webhook is configured, post silent data SMS to it
  const gsmGatewayUrl = process.env.GSM_GATEWAY_URL;
  if (gsmGatewayUrl) {
    try {
      await axios.post(gsmGatewayUrl, {
        recipient: patientPhone,
        payload: ackPayload,
        type: 'REVERSE_ACK',
        timestamp: new Date().toISOString()
      }, { timeout: 3000 });
      console.log(`[GSM Gateway] Successfully pushed ACK payload to local GSM gateway at ${gsmGatewayUrl}`);
    } catch (gatewayErr) {
      console.warn(`[GSM Gateway Webhook Warning] Gateway post failed (${gatewayErr.message}), falling back to SMS.`);
    }
  }

  // 2. Dispatch SMS via Twilio or Mock
  const smsResult = await sendOutboundSMS(patientPhone, ackPayload);

  return {
    success: true,
    ackPayload,
    recipient: patientPhone,
    unitId,
    eta: normalizedEta,
    dispatchedAt: new Date().toISOString(),
    smsResult
  };
}

module.exports = {
  sendOutboundSMS,
  sendReverseAckSMS
};
