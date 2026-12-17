const { db } = require('../config/firebase_config');
const { parseSmsTelemetry } = require('../services/telemetry_parser');
const { sendReverseAckSMS } = require('../services/sms_service');
const axios = require('axios');

// Default In-Memory Initial Store for Instant Out-of-the-Box Rural Command Demo
let emergencyCasesStore = [
  {
    id: '9842',
    caseId: '9842',
    type: 'SNAKEBITE',
    patientName: 'Ramesh Patel',
    bloodGroup: 'O+',
    priority: 'RED',
    status: 'PENDING',
    latitude: 17.3912,
    longitude: 78.4982,
    village: 'Rampur Tanda',
    contactPhone: '+919842012345',
    timestamp: new Date(Date.now() - 3 * 60 * 1000).toISOString(),
    rawPayload: 'EMERG|SNAKEBITE|LAT:17.3912|LON:78.4982|BG:O+|NAME:Ramesh Patel|ID:9842',
    notes: 'Russell viper bite reported near field. Patient experiencing swelling.',
    assignedUnit: null,
    eta: null,
    ackDelivered: false
  },
  {
    id: '8410',
    caseId: '8410',
    type: 'CARDIAC',
    patientName: 'Lakshmi Devi',
    bloodGroup: 'B+',
    priority: 'RED',
    status: 'PENDING',
    latitude: 17.4120,
    longitude: 78.4650,
    village: 'Chandur Village',
    contactPhone: '+919841087654',
    timestamp: new Date(Date.now() - 7 * 60 * 1000).toISOString(),
    rawPayload: 'EMERG|CARDIAC|LAT:17.4120|LON:78.4650|BG:B+|NAME:Lakshmi Devi|ID:8410',
    notes: 'Acute severe chest pain, radiating to left arm. High pulse.',
    assignedUnit: null,
    eta: null,
    ackDelivered: false
  },
  {
    id: '7231',
    caseId: '7231',
    type: 'FRACTURE',
    patientName: 'Kiran Kumar',
    bloodGroup: 'A+',
    priority: 'YELLOW',
    status: 'PENDING',
    latitude: 17.3620,
    longitude: 78.5210,
    village: 'Gudem Colony',
    contactPhone: '+919872314567',
    timestamp: new Date(Date.now() - 15 * 60 * 1000).toISOString(),
    rawPayload: 'EMERG|FRACTURE|LAT:17.3620|LON:78.5210|BG:A+|NAME:Kiran Kumar|ID:7231',
    notes: 'Tractor skid, closed right tibia fracture, conscious.',
    assignedUnit: null,
    eta: null,
    ackDelivered: false
  },
  {
    id: '6104',
    caseId: '6104',
    type: 'FEVER',
    patientName: 'Ananya Sharma',
    bloodGroup: 'AB+',
    priority: 'GREEN',
    status: 'PENDING',
    latitude: 17.4350,
    longitude: 78.5120,
    village: 'Kotapalli',
    contactPhone: '+919861043210',
    timestamp: new Date(Date.now() - 25 * 60 * 1000).toISOString(),
    rawPayload: 'EMERG|FEVER|LAT:17.4350|LON:78.5120|BG:AB+|NAME:Ananya Sharma|ID:6104',
    notes: 'High fever for 3 days, mild dehydration.',
    assignedUnit: null,
    eta: null,
    ackDelivered: false
  }
];

// Hospital Resources State
let hospitalResources = {
  hospitalName: 'District Trauma & Emergency Command Hospital',
  baseLocation: {
    name: 'District Base Hospital HQ',
    latitude: 17.3850,
    longitude: 78.4867,
    address: 'Central Emergency Wing, Sector 4'
  },
  beds: {
    traumaBay: { total: 8, occupied: 5, available: 3 },
    icuBeds: { total: 16, occupied: 12, available: 4 },
    emergencyWard: { total: 30, occupied: 21, available: 9 },
    pediatricEmergency: { total: 10, occupied: 6, available: 4 }
  },
  oxygen: {
    tankPercentage: 86,
    pressureBar: 4.4,
    portableCylindersAvailable: 14,
    status: 'NORMAL' // 'NORMAL' | 'LOW' | 'CRITICAL'
  },
  bloodBankUnits: {
    'O+': 18,
    'O-': 4,
    'A+': 12,
    'A-': 3,
    'B+': 15,
    'B-': 2,
    'AB+': 8,
    'AB-': 2
  },
  ambulances: [
    {
      id: 'AMB-01',
      type: 'ALS (Advanced Life Support)',
      driver: 'Rajesh Goud',
      contact: '+919870011221',
      status: 'AVAILABLE', // 'AVAILABLE' | 'EN_ROUTE' | 'ON_SCENE' | 'MAINTENANCE'
      location: { latitude: 17.3850, longitude: 78.4867 },
      fuelPercent: 92,
      equipment: ['Ventilator', 'Defibrillator', 'Anti-Venom Kit', 'O2 Concentrator']
    },
    {
      id: 'AMB-02',
      type: 'BLS (Basic Life Support)',
      driver: 'Suresh Nayak',
      contact: '+919870022332',
      status: 'AVAILABLE',
      location: { latitude: 17.3875, longitude: 78.4890 },
      fuelPercent: 78,
      equipment: ['Stretcher', 'Basic O2 Kit', 'First Aid Trauma Kit']
    },
    {
      id: 'AMB-03',
      type: '4x4 Rural Terrain Response',
      driver: 'Vikram Singh',
      contact: '+919870033443',
      status: 'AVAILABLE',
      location: { latitude: 17.3810, longitude: 78.4820 },
      fuelPercent: 88,
      equipment: ['All-Terrain Winch', 'Trauma Pack', 'Satellite Beacon', 'Anti-Venom Kit']
    },
    {
      id: 'AMB-04',
      type: 'BLS (Basic Life Support)',
      driver: 'Mohan Lal',
      contact: '+919870044554',
      status: 'EN_ROUTE',
      location: { latitude: 17.4050, longitude: 78.4500 },
      fuelPercent: 65,
      equipment: ['Stretcher', 'Basic O2 Kit']
    }
  ]
};

// Priority Sorting Helper (RED -> YELLOW -> GREEN)
function sortPriority(a, b) {
  const rank = { RED: 1, YELLOW: 2, GREEN: 3 };
  const rankA = rank[a.priority] || 4;
  const rankB = rank[b.priority] || 4;
  if (rankA !== rankB) return rankA - rankB;
  return new Date(b.timestamp).getTime() - new Date(a.timestamp).getTime();
}

/**
 * Ingests inbound raw SMS telemetry from GSM Gateway or Twilio
 * POST /api/sms-inbound
 */
async function handleInboundSMS(req, res) {
  try {
    const rawPayload = req.body.payload || req.body.message || req.body.Body || req.body.text || (typeof req.body === 'string' ? req.body : null);
    const sender = req.body.from || req.body.From || req.body.sender || req.body.phone || '+919842099999';

    if (!rawPayload) {
      return res.status(400).json({
        error: 'Missing SMS payload',
        sampleFormat: 'EMERG|SNAKEBITE|LAT:17.3850|LON:78.4867|BG:O+|NAME:Ramesh|ID:9842'
      });
    }

    // 1. Parse SMS Telemetry & classify priority
    const parsedAlert = parseSmsTelemetry(rawPayload, sender);
    parsedAlert.id = parsedAlert.caseId;
    parsedAlert.assignedUnit = null;
    parsedAlert.eta = null;
    parsedAlert.ackDelivered = false;

    // 2. Persist to Firestore or local store
    try {
      await db.collection('EmergencyCases').doc(parsedAlert.id).set(parsedAlert);
    } catch (e) {
      console.warn('Firestore set fallback to local memory:', e.message);
    }

    // Add or replace in memory store
    const existingIdx = emergencyCasesStore.findIndex(c => c.id === parsedAlert.id);
    if (existingIdx >= 0) {
      emergencyCasesStore[existingIdx] = parsedAlert;
    } else {
      emergencyCasesStore.unshift(parsedAlert);
    }

    // Sort cases
    emergencyCasesStore.sort(sortPriority);

    // 3. Emit real-time Socket.io event to all connected dashboard instances
    const io = req.app.get('io');
    if (io) {
      io.emit('new_emergency_alert', parsedAlert);
      console.log(`[Socket.io] Broadcasted 'new_emergency_alert' -> Case #${parsedAlert.id} [${parsedAlert.priority}]`);
    }

    return res.status(201).json({
      success: true,
      message: 'Inbound SMS telemetry successfully parsed and broadcasted',
      alert: parsedAlert
    });
  } catch (error) {
    console.error('[SMS Ingestion Error]:', error);
    return res.status(500).json({
      error: 'Failed to ingest telemetry payload',
      message: error.message
    });
  }
}

/**
 * Dispatch unit & Trigger Reverse ACK
 * POST /api/emergency/dispatch
 */
async function dispatchEmergencyUnit(req, res) {
  try {
    const { caseId, unitId, eta, patientPhone, driverNotes } = req.body;

    if (!caseId || !unitId || !eta) {
      return res.status(400).json({
        error: 'Missing required parameters: caseId, unitId, eta'
      });
    }

    // 1. Find case
    const targetCase = emergencyCasesStore.find(c => c.id === caseId || c.caseId === caseId);
    const targetPhone = patientPhone || (targetCase ? targetCase.contactPhone : '+919842012345');

    // 2. Send Two-Way Reverse ACK SMS to victim/GSM Gateway
    const ackResult = await sendReverseAckSMS(targetPhone, caseId, unitId, eta);

    // 3. Update case status in database / memory
    const updatedCase = targetCase ? {
      ...targetCase,
      status: 'DISPATCHED',
      assignedUnit: unitId,
      eta: eta.endsWith('M') ? eta : `${eta}M`,
      ackDelivered: true,
      ackTimestamp: new Date().toISOString(),
      driverNotes: driverNotes || ''
    } : {
      id: caseId,
      caseId,
      status: 'DISPATCHED',
      assignedUnit: unitId,
      eta: eta.endsWith('M') ? eta : `${eta}M`,
      ackDelivered: true,
      ackTimestamp: new Date().toISOString(),
      contactPhone: targetPhone,
      priority: 'RED'
    };

    if (targetCase) {
      Object.assign(targetCase, updatedCase);
    } else {
      emergencyCasesStore.unshift(updatedCase);
    }

    // 4. Update ambulance fleet status
    const ambulance = hospitalResources.ambulances.find(a => a.id === unitId);
    if (ambulance) {
      ambulance.status = 'EN_ROUTE';
      ambulance.currentAssignment = caseId;
    }

    // 5. Update Firestore if active
    try {
      await db.collection('EmergencyCases').doc(caseId).update(updatedCase);
    } catch (e) {
      // Ignored for memory fallback
    }

    // 6. Broadcast real-time Socket.io status update
    const io = req.app.get('io');
    if (io) {
      io.emit('status_updated', {
        caseId,
        alert: updatedCase,
        ambulance,
        ackResult
      });
      io.emit('resource_updated', hospitalResources);
      console.log(`[Socket.io] Broadcasted 'status_updated' -> Case #${caseId} Dispatched with ${unitId}`);
    }

    return res.json({
      success: true,
      message: `Ambulance ${unitId} dispatched. Reverse ACK sent to ${targetPhone}`,
      case: updatedCase,
      ackResult
    });
  } catch (error) {
    console.error('[Dispatch Error]:', error);
    return res.status(500).json({
      error: 'Failed to process dispatch and reverse ACK',
      message: error.message
    });
  }
}

/**
 * Get all emergency cases
 * GET /api/emergency/cases
 */
async function getEmergencyCases(req, res) {
  try {
    emergencyCasesStore.sort(sortPriority);
    return res.json({
      success: true,
      count: emergencyCasesStore.length,
      cases: emergencyCasesStore
    });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
}

/**
 * Get Hospital Resource & Fleet Telemetry
 * GET /api/resources/capacity
 */
async function getHospitalResources(req, res) {
  return res.json({
    success: true,
    resources: hospitalResources
  });
}

/**
 * Update Hospital Resources
 * PUT /api/resources/capacity
 */
async function updateHospitalResources(req, res) {
  const updates = req.body;
  if (updates.beds) hospitalResources.beds = { ...hospitalResources.beds, ...updates.beds };
  if (updates.oxygen) hospitalResources.oxygen = { ...hospitalResources.oxygen, ...updates.oxygen };
  if (updates.ambulances) hospitalResources.ambulances = updates.ambulances;

  const io = req.app.get('io');
  if (io) {
    io.emit('resource_updated', hospitalResources);
  }

  return res.json({ success: true, resources: hospitalResources });
}

/**
 * Get GSM Gateway Bridge Status
 * GET /api/gsm/status
 */
async function getGsmGatewayStatus(req, res) {
  return res.json({
    status: 'LISTENING', // 'LISTENING' | 'ONLINE' | 'OFFLINE'
    signalDbm: -68,
    signalQuality: '94%',
    network: 'Airtel GSM 4G/2G Bridge',
    devicePort: 'COM3 / /dev/ttyUSB0',
    activeProtocol: 'PIPE_DELIMITED_TELEMETRY',
    lastHeartbeat: new Date().toISOString()
  });
}

/**
 * Legacy support for triggerSOS and updateCaseStatus
 */
async function triggerSOS(req, res) {
  return handleInboundSMS(req, res);
}

async function updateCaseStatus(req, res) {
  const { caseId } = req.params;
  const { status, assignedUnit } = req.body;
  const target = emergencyCasesStore.find(c => c.id === caseId);
  if (target) {
    target.status = status || target.status;
    if (assignedUnit) target.assignedUnit = assignedUnit;
  }
  const io = req.app.get('io');
  if (io) {
    io.emit('status_updated', { caseId, alert: target });
  }
  return res.json({ success: true, case: target });
}

async function getNearbyCases(req, res) {
  return res.json(emergencyCasesStore);
}

/**
 * Peer AI Consultation & Generation Endpoint Handler (/api/generate, /generate)
 * Refactored to use Raw Dynamic Responses with a Strict Character Limit (strictly under 130 characters).
 * Static category-based template mappings (e.g., hardcoded SNAKE BITE / CARDIAC text) have been removed.
 */
async function handleAiGenerate(req, res) {
  try {
    let query = req.body.query || req.body.patientQuery || req.body.prompt || '';
    let incomingText = req.body.advice || req.body.text || req.body.approvedText || '';

    // Handle Gemini contents payload structure if forwarded
    if (!query && req.body.contents && Array.isArray(req.body.contents)) {
      const firstPart = req.body.contents[0]?.parts?.[0];
      if (firstPart && firstPart.text) {
        query = firstPart.text;
      }
    }

    let dynamicAdvice = '';

    // If dynamic raw text was directly passed through without template substitution, respect it
    if (incomingText && typeof incomingText === 'string' && incomingText.trim().length > 0) {
      dynamicAdvice = incomingText.trim();
    } else if (query && query.trim().length > 0) {
      // Query Gemini API directly if GEMINI_API_KEY is configured in environment
      const geminiApiKey = process.env.GEMINI_API_KEY || '';
      const geminiUrl = `https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-lite-latest:generateContent?key=${geminiApiKey}`;

      if (geminiApiKey) {
        try {
          const payload = {
            systemInstruction: {
              parts: [
                {
                  text: 'Provide concise emergency first-aid advice strictly under 130 characters. Prioritize immediate, life-saving actions.'
                }
              ]
            },
            contents: [
              {
                parts: [
                  {
                    text: `Provide concise emergency first-aid advice strictly under 130 characters. Prioritize immediate, life-saving actions. Query: "${query}"`
                  }
                ]
              }
            ],
            generationConfig: {
              temperature: 0.2,
              maxOutputTokens: 60
            }
          };

          const response = await axios.post(geminiUrl, payload, { timeout: 8000 });
          if (response.status === 200 && response.data) {
            const candidateText = response.data.candidates?.[0]?.content?.parts?.[0]?.text;
            if (candidateText && candidateText.trim().length > 0) {
              dynamicAdvice = candidateText.trim();
            }
          }
        } catch (geminiError) {
          console.warn('[handleAiGenerate] Gemini direct call notice:', geminiError.message);
        }
      } else {
        console.warn('[handleAiGenerate] GEMINI_API_KEY not set in environment; using deterministic emergency fallback.');
      }

      // If remote Gemini call failed or didn't return text, generate raw dynamic advice from query
      if (!dynamicAdvice) {
        dynamicAdvice = `Call 108. Stay calm and monitor breathing for: ${query}`.trim();
      }
    } else {
      dynamicAdvice = 'Call 108 immediately. Keep airway clear, monitor breathing. Rush to nearest Health Centre.';
    }

    // Strictly enforce the hard limit under 130 characters for emergency SMS safety
    if (dynamicAdvice.length > 130) {
      dynamicAdvice = dynamicAdvice.substring(0, 130).trim();
    }

    return res.status(200).json({
      status: 'success',
      advice: dynamicAdvice,
      text: dynamicAdvice,
      candidates: [
        {
          content: {
            parts: [{ text: dynamicAdvice }]
          }
        }
      ],
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.error('[handleAiGenerate Error]:', error);
    return res.status(500).json({ error: 'Failed to process AI generation request', message: error.message });
  }
}

module.exports = {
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
};
