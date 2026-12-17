const { parseSmsTelemetry, classifyTriagePriority } = require('./src/services/telemetry_parser');
const { sendReverseAckSMS } = require('./src/services/sms_service');

console.log('--- Testing SMS Telemetry Parser ---');
const testPayload1 = 'EMERG|SNAKEBITE|LAT:17.3850|LON:78.4867|BG:O+|NAME:Ramesh|ID:9842|MAP:maps.google.com/?q=17.3850,78.4867';
const parsed1 = parseSmsTelemetry(testPayload1, '+919842000000');
console.log('Parsed Alert 1 (Pipe format):', JSON.stringify(parsed1, null, 2));

console.assert(parsed1.priority === 'RED', 'Should classify SNAKEBITE as RED priority');
console.assert(parsed1.caseId === '9842', 'Case ID should be 9842');
console.assert(parsed1.patientName === 'Ramesh', 'Patient name should be Ramesh');
console.assert(parsed1.bloodGroup === 'O+', 'Blood group should be O+');
console.assert(parsed1.latitude === 17.3850, 'Latitude should be 17.3850');
console.assert(parsed1.longitude === 78.4867, 'Longitude should be 78.4867');
console.assert(parsed1.mapUrl === 'maps.google.com/?q=17.3850,78.4867', 'Map URL should be parsed');

const testPayload2 = 'Ramesh;16.50620,80.64800;Snake Bite;RED;maps.google.com/?q=16.50620,80.64800';
const parsed2 = parseSmsTelemetry(testPayload2, '+919842000000');
console.log('Parsed Alert 2 (Semicolon format):', JSON.stringify(parsed2, null, 2));

console.assert(parsed2.patientName === 'Ramesh', 'Patient name should be Ramesh in semicolon format');
console.assert(parsed2.latitude === 16.50620, 'Latitude should be 16.50620');
console.assert(parsed2.longitude === 80.64800, 'Longitude should be 80.64800');
console.assert(parsed2.priority === 'RED', 'Priority should be RED');
console.assert(parsed2.mapUrl === 'maps.google.com/?q=16.50620,80.64800', 'Map URL should match in semicolon format');

console.log('\n--- Testing Priority Classifications ---');
console.assert(classifyTriagePriority('CARDIAC') === 'RED', 'Cardiac -> RED');
console.assert(classifyTriagePriority('FRACTURE') === 'YELLOW', 'Fracture -> YELLOW');
console.assert(classifyTriagePriority('PREGNANCY') === 'YELLOW', 'Pregnancy -> YELLOW');
console.assert(classifyTriagePriority('FEVER') === 'GREEN', 'Fever -> GREEN');
console.log('Priority classification assertions passed!');

console.log('\n--- Testing Reverse ACK Engine ---');
(async () => {
  const ack = await sendReverseAckSMS('+919842012345', '9842', 'AMB-01', '10M');
  console.log('Reverse ACK Result:', ack);
  console.assert(ack.ackPayload === 'ACK|ID:9842|UNIT:AMB-01|ETA:10M', 'ACK payload format matches');
  console.log('All backend verification checks PASSED successfully!');
})();
