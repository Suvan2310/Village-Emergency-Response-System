/**
 * Telemetry Parser & Priority Triage Classifier
 * Ingests and parses delimited raw SMS payloads received from GSM Gateways / Twilio webhooks
 * Format: "EMERG|SNAKEBITE|LAT:17.3850|LON:78.4867|BG:O+|NAME:Ramesh|ID:9842"
 */

// Priority Triage Classification Rules
const TRIAGE_RULES = {
  RED: [
    'snakebite', 'snake bite', 'cardiac', 'heart attack', 'poison', 'poisoning', 
    'severe trauma', 'trauma', 'stroke', 'unconscious', 'severe bleeding', 
    'hemorrhage', 'animal attack', 'head injury', 'chest pain', 'anaphylaxis'
  ],
  YELLOW: [
    'fracture', 'pregnancy', 'labor', 'delivery', 'asthma', 'breathing problem', 
    'respiratory', 'burns', 'burn', 'electric shock', 'accident', 'deep cut', 
    'dehydration', 'high fever with convulsions', 'allergic reaction'
  ],
  GREEN: [
    'fever', 'mild fever', 'cold', 'cough', 'minor cut', 'abrasion', 
    'diarrhea', 'vomiting', 'stomach ache', 'rash', 'weakness', 'sprain', 'general'
  ]
};

/**
 * Classifies the emergency priority level based on emergency keyword
 * @param {string} type 
 * @returns {'RED' | 'YELLOW' | 'GREEN'}
 */
function classifyTriagePriority(type) {
  if (!type) return 'YELLOW';
  const cleanType = type.toLowerCase().trim();

  if (TRIAGE_RULES.RED.some(keyword => cleanType.includes(keyword))) {
    return 'RED';
  }
  if (TRIAGE_RULES.YELLOW.some(keyword => cleanType.includes(keyword))) {
    return 'YELLOW';
  }
  if (TRIAGE_RULES.GREEN.some(keyword => cleanType.includes(keyword))) {
    return 'GREEN';
  }

  return 'YELLOW'; // Default fallback to moderate if uncertain
}

/**
 * Parses raw delimited SMS string
 * Example: "EMERG|SNAKEBITE|LAT:17.3850|LON:78.4867|BG:O+|NAME:Ramesh|ID:9842|PHONE:+919876543210"
 * @param {string} rawMessage - Raw incoming text
 * @param {string} [fallbackPhone] - Sender phone from SMS gateway metadata
 * @returns {Object} Parsed telemetry object
 */
function parseSmsTelemetry(rawMessage, fallbackPhone = '+919876543210') {
  if (!rawMessage || typeof rawMessage !== 'string') {
    throw new Error('Invalid SMS payload: Payload must be a non-empty string');
  }

  const cleanMessage = rawMessage.trim();

  // Check if semicolon format: "USER_ID;LAT,LNG;INTENT;PRIORITY;MAP_URL"
  if (cleanMessage.includes(';') && !cleanMessage.startsWith('EMERG|')) {
    const semiTokens = cleanMessage.split(';').map(t => t.trim());
    if (semiTokens.length >= 4) {
      const patientName = semiTokens[0] || 'Unknown Patient';
      const coords = semiTokens[1] || '17.3850,78.4867';
      const [latStr, lonStr] = coords.split(',').map(c => c.trim());
      const emergencyType = semiTokens[2] || 'GENERAL';
      const priorityStr = semiTokens[3] || 'YELLOW';
      const mapUrl = semiTokens[4] || `maps.google.com/?q=${latStr || '17.3850'},${lonStr || '78.4867'}`;

      const latitude = parseFloat(latStr) || 17.3850;
      const longitude = parseFloat(lonStr) || 78.4867;

      return {
        header: 'EMERG',
        type: emergencyType.toUpperCase(),
        rawPayload: cleanMessage,
        latitude,
        longitude,
        bloodGroup: 'Unknown',
        patientName,
        caseId: `EMG-${Math.floor(1000 + Math.random() * 9000)}`,
        contactPhone: fallbackPhone,
        priority: priorityStr.toUpperCase() === 'RED' || priorityStr.toUpperCase() === 'CRITICAL' ? 'RED' : classifyTriagePriority(emergencyType),
        mapUrl,
        status: 'PENDING',
        timestamp: new Date().toISOString()
      };
    }
  }

  const tokens = cleanMessage.split('|').map(t => t.trim());

  if (tokens.length < 2) {
    throw new Error('Invalid SMS format: Missing mandatory pipe-delimited segments');
  }

  const header = tokens[0].toUpperCase();
  const emergencyType = tokens[1].toUpperCase();

  const parsedData = {
    header,
    type: emergencyType,
    rawPayload: cleanMessage,
    latitude: 17.3850, // Default hospital region fallback
    longitude: 78.4867,
    bloodGroup: 'Unknown',
    patientName: 'Unknown Patient',
    caseId: `EMG-${Math.floor(1000 + Math.random() * 9000)}`,
    contactPhone: fallbackPhone,
    mapUrl: '',
    timestamp: new Date().toISOString()
  };

  // Parse remaining key-value tokens (e.g. LAT:17.3850, LON:78.4867, BG:O+, NAME:Ramesh, ID:9842, MAP:maps.google.com/...)
  for (let i = 2; i < tokens.length; i++) {
    const token = tokens[i];
    const colonIdx = token.indexOf(':');

    if (colonIdx !== -1) {
      const key = token.substring(0, colonIdx).trim().toUpperCase();
      const val = token.substring(colonIdx + 1).trim();

      switch (key) {
        case 'LAT':
        case 'LATITUDE':
          parsedData.latitude = parseFloat(val) || parsedData.latitude;
          break;
        case 'LON':
        case 'LONG':
        case 'LONGITUDE':
          parsedData.longitude = parseFloat(val) || parsedData.longitude;
          break;
        case 'BG':
        case 'BLOOD':
        case 'BLOODGROUP':
          parsedData.bloodGroup = val.toUpperCase();
          break;
        case 'NAME':
        case 'PATIENT':
          parsedData.patientName = val;
          break;
        case 'ID':
        case 'CASEID':
          parsedData.caseId = val;
          break;
        case 'MAP':
        case 'MAPS':
        case 'URL':
          parsedData.mapUrl = val;
          break;
        case 'PHONE':
        case 'TEL':
        case 'MOBILE':
          parsedData.contactPhone = val;
          break;
        case 'VILLAGE':
        case 'LOC':
          parsedData.village = val;
          break;
        case 'NOTE':
        case 'NOTES':
          parsedData.notes = val;
          break;
        default:
          parsedData[key.toLowerCase()] = val;
      }
    }
  }

  // If mapUrl was not explicitly provided in key-value, construct it from coordinates
  if (!parsedData.mapUrl) {
    parsedData.mapUrl = `maps.google.com/?q=${parsedData.latitude},${parsedData.longitude}`;
  }

  // Determine Triage Severity (RED / YELLOW / GREEN)
  parsedData.priority = classifyTriagePriority(emergencyType);
  parsedData.status = 'PENDING';

  return parsedData;
}

module.exports = {
  parseSmsTelemetry,
  classifyTriagePriority,
  TRIAGE_RULES
};
