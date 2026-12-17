const express = require('express');
const router = express.Router();

const { 
  handleInboundSMS,
  dispatchEmergencyUnit,
  getEmergencyCases,
  getHospitalResources,
  updateHospitalResources,
  getGsmGatewayStatus,
  triggerSOS, 
  updateCaseStatus, 
  getNearbyCases,
  handleAiGenerate
} = require('../controllers/emergency_controller');

const { 
  registerUser, 
  verifyProfile 
} = require('../controllers/user_controller');

const { 
  getAnalyticsOverview, 
  exportPDFReport, 
  exportCSVReport 
} = require('../controllers/analytics_controller');

// 1. GSM Inbound Telemetry & Emergency Command Routes
router.post('/sms-inbound', handleInboundSMS);
router.post('/emergency/dispatch', dispatchEmergencyUnit);
router.post('/generate', handleAiGenerate);
router.post('/consultation', handleAiGenerate);
router.get('/emergency/cases', getEmergencyCases);
router.post('/emergency/sos', triggerSOS);
router.put('/emergency/case/:caseId', updateCaseStatus);
router.get('/emergency/nearby', getNearbyCases);

// 2. Hospital Resources & Fleet Capacity Routes
router.get('/resources/capacity', getHospitalResources);
router.put('/resources/capacity', updateHospitalResources);

// 3. GSM Gateway Diagnostics & Heartbeat
router.get('/gsm/status', getGsmGatewayStatus);

// 4. User Profile & ASHA Directory Routes
router.post('/users/register', registerUser);
router.put('/users/verify/:userId', verifyProfile);

// 5. Analytics & Incident Reports Routes
router.get('/analytics/overview', getAnalyticsOverview);
router.get('/analytics/report/pdf', exportPDFReport);
router.get('/analytics/report/csv', exportCSVReport);

module.exports = router;
