import React, { useState, useEffect, useRef } from 'react';
import { io } from 'socket.io-client';
import L from 'leaflet';
import {
  AlertTriangle,
  Radio,
  Ambulance,
  Activity,
  Phone,
  MapPin,
  Clock,
  Send,
  Bed,
  Wind,
  Droplet,
  ShieldAlert,
  CheckCircle2,
  Navigation,
  RefreshCw,
  Volume2,
  VolumeX,
  Plus,
  Compass,
  X,
  Layers,
  ChevronRight,
  ExternalLink,
  Signal,
  Cpu,
  HeartPulse
} from 'lucide-react';

// Default Hospital Base HQ Coordinates
const HOSPITAL_HQ = {
  name: 'District Trauma Base Hospital HQ',
  lat: 17.3850,
  lng: 78.4867,
  address: 'Central Emergency Command, Sector 4'
};

// Haversine distance calculator in KM
function calculateDistanceKm(lat1, lon1, lat2, lon2) {
  const R = 6371; // Radius of Earth in KM
  const dLat = ((lat2 - lat1) * Math.PI) / 180;
  const dLon = ((lon2 - lon1) * Math.PI) / 180;
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos((lat1 * Math.PI) / 180) *
      Math.cos((lat2 * Math.PI) / 180) *
      Math.sin(dLon / 2) *
      Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return parseFloat((R * c).toFixed(2));
}

// Calculate rough ETA in minutes based on rural response speed (approx 45 km/h average)
function calculateEtaMinutes(distanceKm) {
  const avgSpeedKmH = 45;
  const timeHours = distanceKm / avgSpeedKmH;
  const mins = Math.max(3, Math.round(timeHours * 60) + 2); // 2 min prep buffer
  return mins;
}

// Synthesize Emergency Siren using Web Audio API
function playEmergencySiren() {
  try {
    const AudioContext = window.AudioContext || window.webkitAudioContext;
    if (!AudioContext) return;
    const ctx = new AudioContext();
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();

    osc.type = 'sawtooth';
    const now = ctx.currentTime;

    // Siren frequency sweep: 600Hz -> 1000Hz -> 600Hz
    osc.frequency.setValueAtTime(600, now);
    osc.frequency.linearRampToValueAtTime(1000, now + 0.25);
    osc.frequency.linearRampToValueAtTime(600, now + 0.5);
    osc.frequency.linearRampToValueAtTime(1000, now + 0.75);
    osc.frequency.linearRampToValueAtTime(600, now + 1.0);

    gain.gain.setValueAtTime(0.15, now);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 1.1);

    osc.connect(gain);
    gain.connect(ctx.destination);

    osc.start(now);
    osc.stop(now + 1.1);
  } catch (e) {
    console.warn('Audio alert error:', e);
  }
}

export default function HospitalDashboard() {
  // --- State Management ---
  const [alerts, setAlerts] = useState([]);
  const [selectedAlert, setSelectedAlert] = useState(null);
  const [activeFilter, setActiveFilter] = useState('ALL'); // 'ALL' | 'RED' | 'YELLOW' | 'GREEN' | 'PENDING' | 'DISPATCHED'
  const [soundEnabled, setSoundEnabled] = useState(true);
  
  // Resource Drawer & Modals
  const [isResourceDrawerOpen, setIsResourceDrawerOpen] = useState(false);
  const [isDispatchModalOpen, setIsDispatchModalOpen] = useState(false);
  const [isSmsSimulatorOpen, setIsSmsSimulatorOpen] = useState(false);
  const [dispatchTargetAlert, setDispatchTargetAlert] = useState(null);

  // Dispatch Form State
  const [selectedUnit, setSelectedUnit] = useState('AMB-01');
  const [dispatchEta, setDispatchEta] = useState('10M');
  const [driverNotes, setDriverNotes] = useState('');
  const [isSubmittingDispatch, setIsSubmittingDispatch] = useState(false);
  const [dispatchSuccessToast, setDispatchSuccessToast] = useState(null);

  // GSM Bridge State
  const [gsmStatus, setGsmStatus] = useState({
    status: 'LISTENING',
    signalDbm: -68,
    signalQuality: '94%',
    network: 'Airtel GSM 4G/2G Bridge',
    devicePort: 'COM3 / /dev/ttyUSB0',
    lastHeartbeat: new Date().toISOString()
  });

  // Hospital Resources
  const [resources, setResources] = useState({
    hospitalName: 'District Trauma & Emergency Command Hospital',
    beds: {
      traumaBay: { total: 8, occupied: 5, available: 3 },
      icuBeds: { total: 16, occupied: 12, available: 4 },
      emergencyWard: { total: 30, occupied: 21, available: 9 }
    },
    oxygen: {
      tankPercentage: 86,
      pressureBar: 4.4,
      portableCylindersAvailable: 14,
      status: 'NORMAL'
    },
    bloodBankUnits: {
      'O+': 18, 'O-': 4, 'A+': 12, 'A-': 3, 'B+': 15, 'B-': 2, 'AB+': 8, 'AB-': 2
    },
    ambulances: [
      { id: 'AMB-01', type: 'ALS (Advanced Life Support)', driver: 'Rajesh Goud', status: 'AVAILABLE', fuelPercent: 92 },
      { id: 'AMB-02', type: 'BLS (Basic Life Support)', driver: 'Suresh Nayak', status: 'AVAILABLE', fuelPercent: 78 },
      { id: 'AMB-03', type: '4x4 Rural Terrain Response', driver: 'Vikram Singh', status: 'AVAILABLE', fuelPercent: 88 },
      { id: 'AMB-04', type: 'BLS (Basic Life Support)', driver: 'Mohan Lal', status: 'EN_ROUTE', fuelPercent: 65 }
    ]
  });

  // Raw SMS Telemetry Simulator Input
  const [rawSmsInput, setRawSmsInput] = useState('EMERG|SNAKEBITE|LAT:17.3912|LON:78.4982|BG:O+|NAME:Ramesh Patel|ID:9842');
  const [simSenderPhone, setSimSenderPhone] = useState('+919842012345');
  const [isSimulatingSms, setIsSimulatingSms] = useState(false);

  // Map Refs
  const mapContainerRef = useRef(null);
  const mapInstanceRef = useRef(null);
  const markersRef = useRef({});
  const polylineRef = useRef(null);
  const hospitalMarkerRef = useRef(null);

  // --- Initial Data Fetch & Socket.io Setup ---
  useEffect(() => {
    // 1. Fetch Initial Active Cases
    fetch('/api/emergency/cases')
      .then(res => res.json())
      .then(data => {
        if (data.cases) {
          setAlerts(data.cases);
          if (data.cases.length > 0) {
            setSelectedAlert(data.cases[0]);
          }
        }
      })
      .catch(err => console.warn('Failed to load initial cases from API:', err));

    // 2. Fetch Initial Resources
    fetch('/api/resources/capacity')
      .then(res => res.json())
      .then(data => {
        if (data.resources) setResources(data.resources);
      })
      .catch(err => console.warn('Failed to load resources:', err));

    // 3. Fetch GSM Status
    fetch('/api/gsm/status')
      .then(res => res.json())
      .then(data => setGsmStatus(data))
      .catch(err => console.warn('Failed to load GSM status:', err));

    // 4. Initialize Socket.io Connection
    const socket = io({
      transports: ['websocket', 'polling']
    });

    socket.on('connect', () => {
      console.log('✅ Connected to Real-time Emergency Dispatch Socket Hub');
    });

    // Handle New Incoming Emergency Alert
    socket.on('new_emergency_alert', (newAlert) => {
      console.log('🚨 Received new_emergency_alert:', newAlert);
      setAlerts(prev => {
        const filtered = prev.filter(a => a.id !== newAlert.id);
        const updated = [newAlert, ...filtered];
        // Sort priority RED -> YELLOW -> GREEN
        const rank = { RED: 1, YELLOW: 2, GREEN: 3 };
        return updated.sort((a, b) => (rank[a.priority] || 4) - (rank[b.priority] || 4));
      });

      // Sound siren for RED priority alerts
      if (newAlert.priority === 'RED' && soundEnabled) {
        playEmergencySiren();
      }

      // Auto-select and pan if high priority
      if (newAlert.priority === 'RED') {
        setSelectedAlert(newAlert);
      }
    });

    // Handle Status Updates (Dispatch ACK confirmation)
    socket.on('status_updated', ({ caseId, alert: updatedAlert }) => {
      console.log('🔄 Case status updated:', caseId, updatedAlert);
      setAlerts(prev => prev.map(a => a.id === caseId || a.caseId === caseId ? { ...a, ...updatedAlert } : a));
      setSelectedAlert(prev => prev && (prev.id === caseId || prev.caseId === caseId) ? { ...prev, ...updatedAlert } : prev);
    });

    // Handle Resource Updates
    socket.on('resource_updated', (updatedResources) => {
      setResources(updatedResources);
    });

    // Handle Gateway Heartbeats
    socket.on('gateway_heartbeat', (hb) => {
      setGsmStatus(prev => ({ ...prev, ...hb }));
    });

    return () => {
      socket.disconnect();
    };
  }, [soundEnabled]);

  // --- Initialize Leaflet GIS Map ---
  useEffect(() => {
    if (!mapContainerRef.current || mapInstanceRef.current) return;

    // Create Map
    const map = L.map(mapContainerRef.current, {
      center: [HOSPITAL_HQ.lat, HOSPITAL_HQ.lng],
      zoom: 12,
      zoomControl: false
    });

    // Add Dark/Modern OpenStreetMap Layer
    L.tileLayer('https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png', {
      attribution: '&copy; OpenStreetMap contributors &copy; CARTO',
      subdomains: 'abcd',
      maxZoom: 19
    }).addTo(map);

    // Reposition Zoom control to bottom-right
    L.control.zoom({ position: 'bottomright' }).addTo(map);

    // Custom Hospital Base HQ Marker
    const hospitalIcon = L.divIcon({
      className: 'hospital-pulse-marker',
      html: `
        <div class="w-9 h-9 rounded-xl bg-blue-600 border-2 border-blue-200 shadow-xl shadow-blue-500/50 flex items-center justify-center text-white transform -translate-x-1/2 -translate-y-1/2">
          <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M19 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2zM12 7v10M7 12h10"/></svg>
        </div>
      `,
      iconSize: [36, 36],
      iconAnchor: [18, 18]
    });

    const hMarker = L.marker([HOSPITAL_HQ.lat, HOSPITAL_HQ.lng], { icon: hospitalIcon })
      .addTo(map)
      .bindPopup(`
        <div class="text-xs">
          <div class="font-bold text-blue-400 uppercase tracking-wider mb-1 flex items-center gap-1">
            <span class="w-2 h-2 rounded-full bg-blue-500 animate-ping"></span>
            Hospital Command HQ
          </div>
          <div class="font-semibold text-slate-100 text-sm">${HOSPITAL_HQ.name}</div>
          <div class="text-slate-400 mt-1">${HOSPITAL_HQ.address}</div>
          <div class="text-slate-300 font-mono mt-1">${HOSPITAL_HQ.lat.toFixed(4)}, ${HOSPITAL_HQ.lng.toFixed(4)}</div>
        </div>
      `);

    hospitalMarkerRef.current = hMarker;
    mapInstanceRef.current = map;

    return () => {
      map.remove();
      mapInstanceRef.current = null;
    };
  }, []);

  // --- Sync Incident Markers on Leaflet Map ---
  useEffect(() => {
    const map = mapInstanceRef.current;
    if (!map) return;

    // Clear old markers
    Object.values(markersRef.current).forEach(marker => marker.remove());
    markersRef.current = {};

    alerts.forEach(alert => {
      if (!alert.latitude || !alert.longitude) return;

      const isRed = alert.priority === 'RED';
      const isYellow = alert.priority === 'YELLOW';
      const isDispatched = alert.status === 'DISPATCHED';

      const colorClass = isRed
        ? 'bg-red-500 border-red-200 shadow-red-500/50 triage-red-pulse'
        : isYellow
        ? 'bg-amber-500 border-amber-200 shadow-amber-500/50'
        : 'bg-emerald-500 border-emerald-200 shadow-emerald-500/50';

      const iconHtml = `
        <div class="w-8 h-8 rounded-full ${colorClass} border-2 shadow-lg flex items-center justify-center text-white font-bold text-xs transform -translate-x-1/2 -translate-y-1/2 cursor-pointer transition-transform hover:scale-125">
          ${isDispatched ? '🚑' : isRed ? '⚡' : isYellow ? '⚠️' : '🟢'}
        </div>
      `;

      const customIcon = L.divIcon({
        className: `incident-marker-${alert.id}`,
        html: iconHtml,
        iconSize: [32, 32],
        iconAnchor: [16, 16]
      });

      const dist = calculateDistanceKm(HOSPITAL_HQ.lat, HOSPITAL_HQ.lng, alert.latitude, alert.longitude);
      const estEta = calculateEtaMinutes(dist);

      const marker = L.marker([alert.latitude, alert.longitude], { icon: customIcon })
        .addTo(map)
        .bindPopup(`
          <div class="text-xs p-1 min-w-[200px]">
            <div class="flex items-center justify-between gap-2 mb-1.5">
              <span class="px-2 py-0.5 rounded text-[10px] font-bold uppercase tracking-wider ${
                isRed ? 'bg-red-950 text-red-400 border border-red-800' : isYellow ? 'bg-amber-950 text-amber-400 border border-amber-800' : 'bg-emerald-950 text-emerald-400 border border-emerald-800'
              }">${alert.priority} • #${alert.id}</span>
              <span class="text-slate-400 font-medium">${dist} km</span>
            </div>
            <div class="font-bold text-slate-100 text-sm mb-0.5">${alert.patientName}</div>
            <div class="text-slate-300 font-semibold mb-1 flex items-center gap-1.5">
              <span class="text-red-400 font-bold">${alert.type}</span>
              <span class="text-slate-500">•</span>
              <span class="text-amber-300 font-mono">BG: ${alert.bloodGroup}</span>
            </div>
            <div class="text-slate-400 mb-2">${alert.village || 'Rural Location'} (${alert.latitude.toFixed(4)}, ${alert.longitude.toFixed(4)})</div>
            <div class="flex items-center justify-between border-t border-slate-700/60 pt-2 mt-1">
              <span class="text-[11px] text-slate-300">ETA: <strong class="text-cyan-400">${estEta} mins</strong></span>
              <span class="text-[11px] font-bold ${alert.status === 'DISPATCHED' ? 'text-emerald-400' : 'text-amber-400'}">${alert.status}</span>
            </div>
          </div>
        `);

      marker.on('click', () => {
        setSelectedAlert(alert);
      });

      markersRef.current[alert.id] = marker;
    });
  }, [alerts]);

  // --- Dynamic Routing Polyline & Map Pan on Selection ---
  useEffect(() => {
    const map = mapInstanceRef.current;
    if (!map || !selectedAlert || !selectedAlert.latitude || !selectedAlert.longitude) return;

    // Pan map to victim location with smooth animation
    map.flyTo([selectedAlert.latitude, selectedAlert.longitude], 13.5, {
      duration: 1.2
    });

    // Open corresponding marker popup
    if (markersRef.current[selectedAlert.id]) {
      markersRef.current[selectedAlert.id].openPopup();
    }

    // Remove existing polyline
    if (polylineRef.current) {
      polylineRef.current.remove();
    }

    // Draw straight-line / route polyline from Hospital to Victim
    const latlngs = [
      [HOSPITAL_HQ.lat, HOSPITAL_HQ.lng],
      [selectedAlert.latitude, selectedAlert.longitude]
    ];

    const polylineColor = selectedAlert.priority === 'RED' ? '#EF4444' : selectedAlert.priority === 'YELLOW' ? '#F59E0B' : '#10B981';

    const polyline = L.polyline(latlngs, {
      color: polylineColor,
      weight: 3.5,
      opacity: 0.85,
      dashArray: '6, 8',
      lineCap: 'round'
    }).addTo(map);

    polylineRef.current = polyline;
  }, [selectedAlert]);

  // --- Handlers ---
  const handleOpenDispatch = (alert, e) => {
    if (e) e.stopPropagation();
    setDispatchTargetAlert(alert);
    const dist = calculateDistanceKm(HOSPITAL_HQ.lat, HOSPITAL_HQ.lng, alert.latitude, alert.longitude);
    const calculatedMins = calculateEtaMinutes(dist);
    setDispatchEta(`${calculatedMins}M`);
    setIsDispatchModalOpen(true);
  };

  const handleConfirmDispatch = async (e) => {
    e.preventDefault();
    if (!dispatchTargetAlert) return;

    setIsSubmittingDispatch(true);
    try {
      const payload = {
        caseId: dispatchTargetAlert.id || dispatchTargetAlert.caseId,
        unitId: selectedUnit,
        eta: dispatchEta,
        patientPhone: dispatchTargetAlert.contactPhone,
        driverNotes: driverNotes
      };

      const res = await fetch('/api/emergency/dispatch', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload)
      });

      const data = await res.json();
      if (res.ok) {
        setDispatchSuccessToast({
          caseId: payload.caseId,
          unitId: selectedUnit,
          eta: dispatchEta,
          ackPayload: data.ackResult?.ackPayload || `ACK|ID:${payload.caseId}|UNIT:${selectedUnit}|ETA:${dispatchEta}`
        });
        setTimeout(() => setDispatchSuccessToast(null), 6000);
        setIsDispatchModalOpen(false);
      } else {
        alert(`Dispatch failed: ${data.error || 'Server error'}`);
      }
    } catch (err) {
      console.error('Dispatch error:', err);
      alert('Network error communicating with Emergency Dispatcher');
    } finally {
      setIsSubmittingDispatch(false);
    }
  };

  const handleSimulateInboundSms = async (e) => {
    e.preventDefault();
    setIsSimulatingSms(true);
    try {
      const res = await fetch('/api/sms-inbound', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          payload: rawSmsInput,
          from: simSenderPhone
        })
      });

      const data = await res.json();
      if (res.ok) {
        setIsSmsSimulatorOpen(false);
        // Alert will arrive via Socket.io automatically
      } else {
        alert(`SMS Ingestion Error: ${data.error || 'Invalid payload format'}`);
      }
    } catch (err) {
      console.error('Simulation error:', err);
      alert('Failed to connect to backend SMS ingestion API');
    } finally {
      setIsSimulatingSms(false);
    }
  };

  // Quick Preset Simulator Loader
  const loadSimulatorPreset = (preset) => {
    switch (preset) {
      case 'SNAKEBITE':
        setRawSmsInput('EMERG|SNAKEBITE|LAT:17.3912|LON:78.4982|BG:O+|NAME:Ramesh Patel|ID:9842');
        setSimSenderPhone('+919842012345');
        break;
      case 'CARDIAC':
        setRawSmsInput('EMERG|CARDIAC|LAT:17.4120|LON:78.4650|BG:B+|NAME:Lakshmi Devi|ID:8410');
        setSimSenderPhone('+919841087654');
        break;
      case 'FRACTURE':
        setRawSmsInput('EMERG|FRACTURE|LAT:17.3620|LON:78.5210|BG:A+|NAME:Kiran Kumar|ID:7231');
        setSimSenderPhone('+919872314567');
        break;
      case 'PREGNANCY':
        setRawSmsInput('EMERG|PREGNANCY|LAT:17.4200|LON:78.5300|BG:O-|NAME:Sunita Bai|ID:5512');
        setSimSenderPhone('+919855123456');
        break;
      case 'FEVER':
        setRawSmsInput('EMERG|FEVER|LAT:17.4350|LON:78.5120|BG:AB+|NAME:Ananya Sharma|ID:6104');
        setSimSenderPhone('+919861043210');
        break;
      default:
        break;
    }
  };

  // Filter alerts
  const filteredAlerts = alerts.filter(alert => {
    if (activeFilter === 'ALL') return true;
    if (activeFilter === 'RED') return alert.priority === 'RED';
    if (activeFilter === 'YELLOW') return alert.priority === 'YELLOW';
    if (activeFilter === 'GREEN') return alert.priority === 'GREEN';
    if (activeFilter === 'PENDING') return alert.status === 'PENDING';
    if (activeFilter === 'DISPATCHED') return alert.status === 'DISPATCHED';
    return true;
  });

  const redCount = alerts.filter(a => a.priority === 'RED').length;
  const yellowCount = alerts.filter(a => a.priority === 'YELLOW').length;
  const greenCount = alerts.filter(a => a.priority === 'GREEN').length;
  const pendingCount = alerts.filter(a => a.status === 'PENDING').length;

  return (
    <div className="h-screen w-screen flex flex-col bg-navy-950 text-slate-100 overflow-hidden font-sans">
      
      {/* ========================================================================= */}
      {/* 1. TOP COMMAND BAR & GSM GATEWAY STATUS INDICATOR                         */}
      {/* ========================================================================= */}
      <header className="h-16 bg-navy-900/90 border-b border-slate-800/80 px-4 md:px-6 flex items-center justify-between shrink-0 z-30 backdrop-blur-md">
        
        {/* Left: Branding & Hospital Base Title */}
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl bg-gradient-to-br from-red-600 to-rose-700 p-0.5 shadow-lg shadow-red-600/30 flex items-center justify-center">
            <div className="w-full h-full bg-navy-950/40 rounded-[10px] flex items-center justify-center">
              <HeartPulse className="w-5 h-5 text-red-400 animate-pulse" />
            </div>
          </div>
          <div>
            <div className="flex items-center gap-2">
              <h1 className="text-base md:text-lg font-extrabold tracking-tight text-white font-display">
                EMERGENCY DISPATCH COMMAND
              </h1>
              <span className="hidden sm:inline-block px-2 py-0.5 rounded-full text-[10px] font-bold uppercase tracking-wider bg-red-950 text-red-400 border border-red-800/60">
                Live Telemetry
              </span>
            </div>
            <p className="text-xs text-slate-400 hidden md:block">
              {resources.hospitalName} • Base GPS: 17.3850° N, 78.4867° E
            </p>
          </div>
        </div>

        {/* Center: Live Incident Ticker / KPI Pills */}
        <div className="hidden lg:flex items-center gap-3">
          <div className="flex items-center gap-2 px-3 py-1.5 rounded-lg bg-red-950/40 border border-red-800/50 text-red-300 text-xs font-semibold">
            <span className="w-2 h-2 rounded-full bg-red-500 animate-ping"></span>
            <span>CRITICAL (RED): <strong className="text-white text-sm font-bold ml-1">{redCount}</strong></span>
          </div>
          <div className="flex items-center gap-2 px-3 py-1.5 rounded-lg bg-amber-950/40 border border-amber-800/50 text-amber-300 text-xs font-semibold">
            <span className="w-2 h-2 rounded-full bg-amber-500"></span>
            <span>MODERATE: <strong className="text-white text-sm font-bold ml-1">{yellowCount}</strong></span>
          </div>
          <div className="flex items-center gap-2 px-3 py-1.5 rounded-lg bg-slate-900 border border-slate-700/60 text-slate-300 text-xs font-semibold">
            <span>PENDING ACTION: <strong className="text-amber-400 text-sm font-bold ml-1">{pendingCount}</strong></span>
          </div>
        </div>

        {/* Right: GSM Gateway Bridge Status & Action Controls */}
        <div className="flex items-center gap-3">
          
          {/* GSM Bridge Status Badge */}
          <div className="hidden sm:flex items-center gap-2.5 px-3 py-1.5 rounded-lg bg-slate-900/90 border border-slate-700/70 text-xs shadow-inner">
            <div className="relative flex items-center justify-center">
              <span className="w-2.5 h-2.5 rounded-full bg-emerald-500"></span>
              <span className="absolute w-4 h-4 rounded-full bg-emerald-500/40 animate-ping"></span>
            </div>
            <div>
              <div className="flex items-center gap-1.5 font-bold text-slate-200">
                <span>GSM BRIDGE:</span>
                <span className="text-emerald-400 font-mono text-[11px] uppercase tracking-wider">{gsmStatus.status}</span>
              </div>
              <div className="text-[10px] text-slate-400 flex items-center gap-1 font-mono">
                <Signal className="w-2.5 h-2.5 text-emerald-400" />
                <span>{gsmStatus.signalDbm} dBm ({gsmStatus.signalQuality})</span>
              </div>
            </div>
          </div>

          {/* Siren / Sound Toggle */}
          <button
            onClick={() => setSoundEnabled(!soundEnabled)}
            title={soundEnabled ? 'Emergency Siren Alert Enabled' : 'Siren Muted'}
            className={`p-2 rounded-lg border transition-all ${
              soundEnabled
                ? 'bg-red-950/60 border-red-700/60 text-red-400 hover:bg-red-900/80'
                : 'bg-slate-900 border-slate-700 text-slate-500 hover:text-slate-300'
            }`}
          >
            {soundEnabled ? <Volume2 className="w-4 h-4" /> : <VolumeX className="w-4 h-4" />}
          </button>

          {/* Test / Simulator Trigger */}
          <button
            onClick={() => setIsSmsSimulatorOpen(true)}
            className="flex items-center gap-1.5 px-3 py-2 rounded-lg bg-gradient-to-r from-amber-600 to-orange-600 hover:from-amber-500 hover:to-orange-500 text-white text-xs font-bold shadow-md shadow-amber-600/20 transition-all cursor-pointer"
          >
            <Radio className="w-3.5 h-3.5 animate-pulse" />
            <span>Simulate SMS</span>
          </button>

          {/* Resource Drawer Trigger */}
          <button
            onClick={() => setIsResourceDrawerOpen(true)}
            className="flex items-center gap-1.5 px-3 py-2 rounded-lg bg-blue-600 hover:bg-blue-500 text-white text-xs font-bold shadow-md shadow-blue-600/20 transition-all cursor-pointer"
          >
            <Activity className="w-3.5 h-3.5" />
            <span className="hidden md:inline">Hospital Capacity</span>
          </button>
        </div>
      </header>

      {/* ========================================================================= */}
      {/* 2. MAIN WORKSPACE: TRIAGE FEED (LEFT) + LEAFLET GIS MAP (RIGHT)             */}
      {/* ========================================================================= */}
      <div className="flex-1 flex flex-col md:flex-row overflow-hidden relative">
        
        {/* --- LEFT PANEL: REAL-TIME TRIAGE & INCIDENT FEED --- */}
        <div className="w-full md:w-[460px] lg:w-[490px] xl:w-[520px] bg-navy-900/95 border-r border-slate-800/90 flex flex-col shrink-0 z-10">
          
          {/* Feed Header & Filters */}
          <div className="p-3.5 border-b border-slate-800/80 bg-navy-950/40">
            <div className="flex items-center justify-between mb-2.5">
              <div className="flex items-center gap-2">
                <ShieldAlert className="w-4 h-4 text-red-400" />
                <h2 className="text-xs font-bold uppercase tracking-wider text-slate-300">
                  Live Emergency Feed ({filteredAlerts.length})
                </h2>
              </div>
              <span className="text-[11px] text-slate-400 font-mono">
                Auto-sorted: <strong className="text-red-400">RED</strong> &gt; <strong className="text-amber-400">YEL</strong> &gt; <strong className="text-emerald-400">GRN</strong>
              </span>
            </div>

            {/* Filter Pills */}
            <div className="flex items-center gap-1.5 overflow-x-auto pb-1 text-xs">
              {[
                { id: 'ALL', label: 'All', count: alerts.length },
                { id: 'RED', label: 'Critical (RED)', count: redCount, color: 'text-red-400 border-red-800/70 bg-red-950/40' },
                { id: 'YELLOW', label: 'Moderate', count: yellowCount, color: 'text-amber-400 border-amber-800/70 bg-amber-950/40' },
                { id: 'GREEN', label: 'Mild', count: greenCount, color: 'text-emerald-400 border-emerald-800/70 bg-emerald-950/40' },
                { id: 'PENDING', label: 'Pending', count: pendingCount }
              ].map(f => (
                <button
                  key={f.id}
                  onClick={() => setActiveFilter(f.id)}
                  className={`px-2.5 py-1 rounded-md text-[11px] font-semibold whitespace-nowrap border transition-all cursor-pointer ${
                    activeFilter === f.id
                      ? 'bg-blue-600 border-blue-400 text-white shadow-sm'
                      : f.color || 'bg-slate-900 border-slate-800 text-slate-400 hover:text-slate-200 hover:bg-slate-800'
                  }`}
                >
                  {f.label} <span className="opacity-75 font-mono ml-0.5">({f.count})</span>
                </button>
              ))}
            </div>
          </div>

          {/* Cards Scrollable Container */}
          <div className="flex-1 overflow-y-auto p-3 space-y-3">
            {filteredAlerts.length === 0 ? (
              <div className="h-48 flex flex-col items-center justify-center text-center p-6 border border-dashed border-slate-800 rounded-xl">
                <CheckCircle2 className="w-8 h-8 text-emerald-500 mb-2" />
                <p className="text-sm font-semibold text-slate-300">No Incidents Matching Filter</p>
                <p className="text-xs text-slate-500 mt-1">Telemetry gateway listening for incoming SMS payloads.</p>
              </div>
            ) : (
              filteredAlerts.map(alert => {
                const isSelected = selectedAlert?.id === alert.id;
                const isRed = alert.priority === 'RED';
                const isYellow = alert.priority === 'YELLOW';
                const isDispatched = alert.status === 'DISPATCHED';

                const dist = calculateDistanceKm(HOSPITAL_HQ.lat, HOSPITAL_HQ.lng, alert.latitude, alert.longitude);
                const estEta = calculateEtaMinutes(dist);

                return (
                  <div
                    key={alert.id}
                    onClick={() => setSelectedAlert(alert)}
                    className={`rounded-xl p-3.5 border transition-all cursor-pointer relative overflow-hidden ${
                      isSelected
                        ? isRed
                          ? 'glass-panel-glow-red ring-2 ring-red-500/70'
                          : isYellow
                          ? 'glass-panel-glow-yellow ring-2 ring-amber-500/70'
                          : 'glass-panel-glow-green ring-2 ring-emerald-500/70'
                        : isRed
                        ? 'bg-slate-900/90 border-red-900/40 hover:border-red-600/60'
                        : isYellow
                        ? 'bg-slate-900/90 border-amber-900/40 hover:border-amber-600/60'
                        : 'bg-slate-900/90 border-slate-800 hover:border-slate-700'
                    }`}
                  >
                    {/* Pulsing beacon bar for RED Critical alerts */}
                    {isRed && (
                      <div className="absolute top-0 left-0 right-0 h-1 bg-gradient-to-r from-red-600 via-rose-500 to-red-600 animate-pulse" />
                    )}

                    {/* Card Top Row: Priority Badge, Case ID, Elapsed Time */}
                    <div className="flex items-center justify-between gap-2 mb-2">
                      <div className="flex items-center gap-2">
                        <span
                          className={`px-2 py-0.5 rounded text-[10px] font-extrabold uppercase tracking-wider flex items-center gap-1.5 ${
                            isRed
                              ? 'bg-red-500 text-white shadow-sm shadow-red-500/50'
                              : isYellow
                              ? 'bg-amber-500 text-slate-950 font-black'
                              : 'bg-emerald-600 text-white'
                          }`}
                        >
                          {isRed && <span className="w-1.5 h-1.5 rounded-full bg-white animate-ping"></span>}
                          {alert.priority} PRIORITY
                        </span>
                        <span className="text-[11px] font-mono font-bold text-slate-400">
                          #{alert.id}
                        </span>
                      </div>

                      <div className="flex items-center gap-1 text-[11px] text-slate-400 font-mono">
                        <Clock className="w-3 h-3 text-slate-500" />
                        <span>{new Date(alert.timestamp).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}</span>
                      </div>
                    </div>

                    {/* Victim Name & Emergency Classification */}
                    <div className="flex items-start justify-between gap-2 mb-2">
                      <div>
                        <h3 className="text-base font-bold text-white tracking-tight flex items-center gap-2 font-display">
                          {alert.patientName}
                          <span className="text-[11px] font-mono px-1.5 py-0.2 rounded bg-slate-800 text-rose-300 border border-slate-700 font-normal">
                            BG: {alert.bloodGroup}
                          </span>
                        </h3>
                        <div className="text-xs text-rose-400 font-semibold mt-0.5 flex items-center gap-1.5">
                          <AlertTriangle className="w-3.5 h-3.5 text-rose-400 shrink-0" />
                          <span>{alert.type} EMERGENCY</span>
                        </div>
                      </div>

                      {/* Status Badge */}
                      <div>
                        {isDispatched ? (
                          <span className="px-2 py-0.5 rounded-md text-[10px] font-bold uppercase tracking-wider bg-emerald-950 text-emerald-300 border border-emerald-700/80 flex items-center gap-1">
                            <CheckCircle2 className="w-3 h-3 text-emerald-400" />
                            ACK DELIVERED
                          </span>
                        ) : (
                          <span className="px-2 py-0.5 rounded-md text-[10px] font-bold uppercase tracking-wider bg-amber-950 text-amber-400 border border-amber-700/80 flex items-center gap-1">
                            <span className="w-1.5 h-1.5 rounded-full bg-amber-400 animate-ping"></span>
                            PENDING
                          </span>
                        )}
                      </div>
                    </div>

                    {/* Notes & Location Metadata */}
                    {alert.notes && (
                      <p className="text-xs text-slate-300 mb-2.5 line-clamp-2 bg-navy-950/60 p-2 rounded-lg border border-slate-800/80">
                        "{alert.notes}"
                      </p>
                    )}

                    <div className="grid grid-cols-2 gap-2 text-[11px] text-slate-400 mb-3 bg-slate-950/40 p-2 rounded-lg border border-slate-800/60 font-mono">
                      <div className="flex items-center gap-1.5">
                        <MapPin className="w-3.5 h-3.5 text-blue-400 shrink-0" />
                        <span className="truncate">{alert.village || 'Rural Sector'}</span>
                      </div>
                      <div className="flex items-center gap-1.5">
                        <Phone className="w-3.5 h-3.5 text-emerald-400 shrink-0" />
                        <span className="truncate">{alert.contactPhone}</span>
                      </div>
                      <div className="flex items-center gap-1.5">
                        <Navigation className="w-3.5 h-3.5 text-amber-400 shrink-0" />
                        <span>Distance: <strong className="text-slate-200">{dist} km</strong></span>
                      </div>
                      <div className="flex items-center gap-1.5">
                        <Clock className="w-3.5 h-3.5 text-cyan-400 shrink-0" />
                        <span>Est. ETA: <strong className="text-cyan-300">{estEta} min</strong></span>
                      </div>
                    </div>

                    {/* Action Bar: Dispatched Unit Details or Dispatch CTA */}
                    {isDispatched ? (
                      <div className="flex items-center justify-between text-xs p-2 rounded-lg bg-emerald-950/50 border border-emerald-800/60 text-emerald-200">
                        <div className="flex items-center gap-2">
                          <Ambulance className="w-4 h-4 text-emerald-400" />
                          <span className="font-semibold">Unit: <strong className="text-white">{alert.assignedUnit}</strong></span>
                          <span className="text-emerald-400 font-mono font-bold">• ETA: {alert.eta}</span>
                        </div>
                        <span className="text-[10px] text-emerald-400/80 font-mono">Reverse SMS Sent</span>
                      </div>
                    ) : (
                      <div className="flex items-center gap-2">
                        <button
                          onClick={(e) => handleOpenDispatch(alert, e)}
                          className="flex-1 py-2 px-3 rounded-lg bg-gradient-to-r from-red-600 to-rose-600 hover:from-red-500 hover:to-rose-500 text-white text-xs font-bold shadow-md shadow-red-600/30 flex items-center justify-center gap-2 transition-all cursor-pointer"
                        >
                          <Ambulance className="w-3.5 h-3.5" />
                          <span>Dispatch Unit & Send ACK</span>
                        </button>
                        <button
                          onClick={(e) => {
                            e.stopPropagation();
                            setSelectedAlert(alert);
                          }}
                          title="Locate and Center on GIS Map"
                          className="p-2 rounded-lg bg-slate-800 hover:bg-slate-700 text-slate-300 hover:text-white border border-slate-700 transition-all cursor-pointer"
                        >
                          <Compass className="w-4 h-4" />
                        </button>
                      </div>
                    )}
                  </div>
                );
              })
            )}
          </div>
        </div>

        {/* --- RIGHT PANEL: LEAFLET GIS MAP & ACTIVE TELEMETRY OVERLAY --- */}
        <div className="flex-1 relative flex flex-col overflow-hidden">
          
          {/* Leaflet Map DOM Container */}
          <div ref={mapContainerRef} className="w-full h-full dark-tiles z-0" />

          {/* Floating Map Header / GIS Metric Overlay */}
          <div className="absolute top-4 left-4 z-10 flex flex-col gap-2 max-w-sm pointer-events-none">
            
            {/* GIS Overview Card */}
            <div className="glass-panel p-3 rounded-xl shadow-2xl pointer-events-auto border border-slate-700/60">
              <div className="flex items-center justify-between gap-3 mb-1">
                <div className="flex items-center gap-2">
                  <Layers className="w-4 h-4 text-blue-400" />
                  <span className="text-xs font-bold uppercase tracking-wider text-slate-200">
                    GIS Tactical View
                  </span>
                </div>
                <span className="text-[10px] font-mono px-1.5 py-0.5 rounded bg-blue-950 text-blue-300 border border-blue-800">
                  OpenStreetMap / Carto
                </span>
              </div>
              <div className="text-xs text-slate-400">
                Hospital Base: <span className="text-slate-200 font-semibold">{HOSPITAL_HQ.name}</span>
              </div>
            </div>

            {/* Selected Route Inspector Badge (When an alert is clicked) */}
            {selectedAlert && (
              <div className={`glass-panel p-3 rounded-xl shadow-2xl pointer-events-auto border transition-all ${
                selectedAlert.priority === 'RED' ? 'border-red-600/60' : 'border-amber-600/60'
              }`}>
                <div className="flex items-center justify-between gap-2 mb-1.5">
                  <span className="text-[10px] font-bold uppercase tracking-wider text-rose-400 flex items-center gap-1">
                    <Navigation className="w-3 h-3" />
                    Routing Telemetry
                  </span>
                  <span className="text-[10px] font-mono text-slate-400">#{selectedAlert.id}</span>
                </div>
                <div className="text-sm font-bold text-white mb-1">{selectedAlert.patientName} ({selectedAlert.type})</div>
                
                <div className="grid grid-cols-2 gap-2 text-xs font-mono bg-slate-950/60 p-2 rounded-lg border border-slate-800">
                  <div>
                    <span className="text-slate-500 text-[10px] block">STRAIGHT-LINE DIST</span>
                    <strong className="text-slate-100 text-sm">
                      {calculateDistanceKm(HOSPITAL_HQ.lat, HOSPITAL_HQ.lng, selectedAlert.latitude, selectedAlert.longitude)} km
                    </strong>
                  </div>
                  <div>
                    <span className="text-slate-500 text-[10px] block">RURAL DRIVE ETA</span>
                    <strong className="text-cyan-400 text-sm">
                      ~{calculateEtaMinutes(calculateDistanceKm(HOSPITAL_HQ.lat, HOSPITAL_HQ.lng, selectedAlert.latitude, selectedAlert.longitude))} mins
                    </strong>
                  </div>
                </div>

                {selectedAlert.status !== 'DISPATCHED' && (
                  <button
                    onClick={() => handleOpenDispatch(selectedAlert)}
                    className="w-full mt-2 py-1.5 px-3 rounded-lg bg-red-600 hover:bg-red-500 text-white text-xs font-bold flex items-center justify-center gap-1.5 transition-all shadow-md shadow-red-600/30 cursor-pointer"
                  >
                    <Ambulance className="w-3.5 h-3.5" />
                    <span>Quick Dispatch Unit</span>
                  </button>
                )}
              </div>
            )}
          </div>

          {/* Reverse ACK Confirmation Toast */}
          {dispatchSuccessToast && (
            <div className="absolute bottom-6 left-1/2 -translate-x-1/2 z-30 max-w-md w-full px-4 animate-bounce">
              <div className="bg-emerald-950/95 border-2 border-emerald-500 text-emerald-100 p-4 rounded-xl shadow-2xl backdrop-blur-md flex items-start gap-3">
                <div className="w-8 h-8 rounded-lg bg-emerald-600 flex items-center justify-center shrink-0">
                  <CheckCircle2 className="w-5 h-5 text-white" />
                </div>
                <div className="flex-1">
                  <h4 className="font-bold text-sm text-white flex items-center justify-between">
                    <span>Ambulance Dispatched & Reverse ACK Sent!</span>
                    <span className="text-[10px] font-mono text-emerald-400">Case #{dispatchSuccessToast.caseId}</span>
                  </h4>
                  <p className="text-xs text-emerald-200/90 mt-1">
                    Assigned: <strong className="text-white">{dispatchSuccessToast.unitId}</strong> (ETA: {dispatchSuccessToast.eta})
                  </p>
                  <div className="mt-2 p-1.5 rounded bg-black/40 font-mono text-[11px] text-emerald-300 border border-emerald-800">
                    Transmitted Payload: "{dispatchSuccessToast.ackPayload}"
                  </div>
                </div>
              </div>
            </div>
          )}

          {/* Floating Map Legend (Bottom Left) */}
          <div className="absolute bottom-4 left-4 z-10 glass-panel px-3 py-2 rounded-xl text-[11px] flex items-center gap-3 border border-slate-700/60 shadow-lg">
            <div className="flex items-center gap-1.5">
              <span className="w-2.5 h-2.5 rounded-full bg-blue-500"></span>
              <span className="text-slate-300 font-medium">Hospital Base</span>
            </div>
            <div className="flex items-center gap-1.5">
              <span className="w-2.5 h-2.5 rounded-full bg-red-500"></span>
              <span className="text-slate-300 font-medium">RED (Critical)</span>
            </div>
            <div className="flex items-center gap-1.5">
              <span className="w-2.5 h-2.5 rounded-full bg-amber-500"></span>
              <span className="text-slate-300 font-medium">YELLOW (Moderate)</span>
            </div>
            <div className="flex items-center gap-1.5">
              <span className="w-2.5 h-2.5 rounded-full bg-emerald-500"></span>
              <span className="text-slate-300 font-medium">GREEN (Mild)</span>
            </div>
          </div>
        </div>
      </div>

      {/* ========================================================================= */}
      {/* 3. MODAL: CLOSED-LOOP TWO-WAY REVERSE ACK DISPATCH ENGINE                  */}
      {/* ========================================================================= */}
      {isDispatchModalOpen && dispatchTargetAlert && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 backdrop-blur-sm p-4">
          <div className="w-full max-w-lg bg-navy-900 border border-slate-700 rounded-2xl shadow-2xl overflow-hidden animate-in fade-in zoom-in-95 duration-150">
            
            {/* Modal Header */}
            <div className="px-6 py-4 bg-navy-950/80 border-b border-slate-800 flex items-center justify-between">
              <div className="flex items-center gap-2.5">
                <div className="w-8 h-8 rounded-lg bg-red-600/20 border border-red-500/40 flex items-center justify-center text-red-400">
                  <Ambulance className="w-4 h-4" />
                </div>
                <div>
                  <h3 className="text-base font-bold text-white font-display">Dispatch Emergency Unit & Reverse ACK</h3>
                  <p className="text-xs text-slate-400 font-mono">Case #{dispatchTargetAlert.id} • {dispatchTargetAlert.patientName}</p>
                </div>
              </div>
              <button
                onClick={() => setIsDispatchModalOpen(false)}
                className="p-1 rounded-lg text-slate-400 hover:text-white hover:bg-slate-800 transition-colors"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {/* Modal Body / Form */}
            <form onSubmit={handleConfirmDispatch} className="p-6 space-y-4">
              
              {/* Incident Summary Box */}
              <div className="p-3.5 rounded-xl bg-slate-950/60 border border-slate-800 text-xs space-y-1.5">
                <div className="flex items-center justify-between text-slate-400">
                  <span>Emergency Condition:</span>
                  <span className="font-bold text-red-400 uppercase">{dispatchTargetAlert.type} ({dispatchTargetAlert.priority})</span>
                </div>
                <div className="flex items-center justify-between text-slate-400">
                  <span>Patient / Blood Group:</span>
                  <span className="font-semibold text-slate-200">{dispatchTargetAlert.patientName} (BG: {dispatchTargetAlert.bloodGroup})</span>
                </div>
                <div className="flex items-center justify-between text-slate-400">
                  <span>Target Phone:</span>
                  <span className="font-mono text-emerald-400">{dispatchTargetAlert.contactPhone}</span>
                </div>
              </div>

              {/* Ambulance Unit Selector */}
              <div>
                <label className="block text-xs font-bold uppercase tracking-wider text-slate-300 mb-1.5">
                  Select Ambulance Unit
                </label>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                  {resources.ambulances.map(amb => (
                    <button
                      type="button"
                      key={amb.id}
                      onClick={() => setSelectedUnit(amb.id)}
                      className={`p-3 rounded-xl border text-left transition-all ${
                        selectedUnit === amb.id
                          ? 'bg-blue-950/80 border-blue-500 ring-2 ring-blue-500/40 text-white'
                          : 'bg-slate-950/40 border-slate-800 text-slate-300 hover:border-slate-700'
                      }`}
                    >
                      <div className="flex items-center justify-between mb-1">
                        <span className="font-bold text-sm">{amb.id}</span>
                        <span className={`text-[10px] font-bold px-1.5 py-0.5 rounded ${
                          amb.status === 'AVAILABLE' ? 'bg-emerald-950 text-emerald-400 border border-emerald-800' : 'bg-blue-950 text-blue-400 border border-blue-800'
                        }`}>
                          {amb.status}
                        </span>
                      </div>
                      <div className="text-xs text-slate-400 truncate">{amb.type}</div>
                      <div className="text-[11px] text-slate-500 mt-1">Driver: {amb.driver}</div>
                    </button>
                  ))}
                </div>
              </div>

              {/* Estimated Arrival Time (ETA) */}
              <div>
                <label className="block text-xs font-bold uppercase tracking-wider text-slate-300 mb-1.5">
                  Estimated Arrival Time (ETA)
                </label>
                <div className="flex items-center gap-2">
                  {['5M', '10M', '15M', '20M', '30M'].map(time => (
                    <button
                      type="button"
                      key={time}
                      onClick={() => setDispatchEta(time)}
                      className={`flex-1 py-2 rounded-lg text-xs font-bold font-mono border transition-all ${
                        dispatchEta === time
                          ? 'bg-red-600 border-red-500 text-white'
                          : 'bg-slate-950/50 border-slate-800 text-slate-400 hover:text-slate-200'
                      }`}
                    >
                      {time}
                    </button>
                  ))}
                </div>
              </div>

              {/* Driver Special Instructions */}
              <div>
                <label className="block text-xs font-bold uppercase tracking-wider text-slate-300 mb-1.5">
                  Paramedic / Triage Notes (Optional)
                </label>
                <input
                  type="text"
                  placeholder="e.g. Anti-venom vial prepped, oxygen mask needed"
                  value={driverNotes}
                  onChange={(e) => setDriverNotes(e.target.value)}
                  className="w-full px-3 py-2 rounded-lg bg-slate-950 border border-slate-800 text-xs text-slate-100 placeholder-slate-500 focus:outline-none focus:border-blue-500"
                />
              </div>

              {/* Reverse ACK Payload Live Preview */}
              <div className="p-3 rounded-xl bg-blue-950/30 border border-blue-800/50">
                <div className="text-[10px] font-bold uppercase tracking-wider text-blue-400 mb-1 flex items-center gap-1.5">
                  <Radio className="w-3 h-3" />
                  <span>Reverse SMS ACK Payload Preview (Sent to Victim Device)</span>
                </div>
                <div className="font-mono text-xs font-bold text-emerald-400 bg-black/50 p-2 rounded border border-blue-900/60">
                  ACK|ID:{dispatchTargetAlert.id}|UNIT:{selectedUnit}|ETA:{dispatchEta}
                </div>
              </div>

              {/* Submit Buttons */}
              <div className="flex items-center gap-3 pt-2">
                <button
                  type="button"
                  onClick={() => setIsDispatchModalOpen(false)}
                  className="flex-1 py-2.5 rounded-xl border border-slate-700 bg-slate-800 hover:bg-slate-700 text-slate-300 font-semibold text-xs transition-colors cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={isSubmittingDispatch}
                  className="flex-1 py-2.5 rounded-xl bg-gradient-to-r from-red-600 to-rose-600 hover:from-red-500 hover:to-rose-500 text-white font-bold text-xs shadow-lg shadow-red-600/30 flex items-center justify-center gap-2 transition-all cursor-pointer disabled:opacity-50"
                >
                  {isSubmittingDispatch ? (
                    <>
                      <RefreshCw className="w-3.5 h-3.5 animate-spin" />
                      <span>Transmitting ACK...</span>
                    </>
                  ) : (
                    <>
                      <Send className="w-3.5 h-3.5" />
                      <span>Confirm Dispatch & ACK</span>
                    </>
                  )}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* ========================================================================= */}
      {/* 4. DRAWER: RESOURCE & FLEET CAPACITY MONITOR PANEL                        */}
      {/* ========================================================================= */}
      {isResourceDrawerOpen && (
        <div className="fixed inset-0 z-50 flex justify-end bg-black/60 backdrop-blur-xs">
          <div className="w-full max-w-md bg-navy-900 border-l border-slate-800 h-full flex flex-col shadow-2xl animate-in slide-in-from-right duration-200">
            
            {/* Drawer Header */}
            <div className="p-5 bg-navy-950 border-b border-slate-800 flex items-center justify-between">
              <div className="flex items-center gap-2.5">
                <Activity className="w-5 h-5 text-blue-400" />
                <div>
                  <h3 className="text-base font-bold text-white font-display">Hospital Resource & Fleet Panel</h3>
                  <p className="text-xs text-slate-400">Live ICU, Oxygen & Ambulance Inventory</p>
                </div>
              </div>
              <button
                onClick={() => setIsResourceDrawerOpen(false)}
                className="p-1 rounded-lg text-slate-400 hover:text-white hover:bg-slate-800"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {/* Drawer Content */}
            <div className="flex-1 overflow-y-auto p-5 space-y-5">
              
              {/* Emergency & Trauma Bed Availability */}
              <div className="p-4 rounded-xl bg-slate-950/60 border border-slate-800">
                <div className="flex items-center justify-between mb-3">
                  <div className="flex items-center gap-2">
                    <Bed className="w-4 h-4 text-blue-400" />
                    <h4 className="text-xs font-bold uppercase tracking-wider text-slate-200">Bed Occupancy</h4>
                  </div>
                  <span className="text-[11px] font-mono text-emerald-400">
                    {resources.beds.traumaBay.available + resources.beds.icuBeds.available} Available
                  </span>
                </div>

                <div className="space-y-3">
                  <div>
                    <div className="flex justify-between text-xs mb-1">
                      <span className="text-slate-400">Trauma Bay Resuscitation:</span>
                      <span className="font-bold text-slate-200">{resources.beds.traumaBay.available} of {resources.beds.traumaBay.total} Free</span>
                    </div>
                    <div className="w-full h-2 rounded-full bg-slate-800 overflow-hidden">
                      <div
                        className="h-full bg-red-500 rounded-full"
                        style={{ width: `${(resources.beds.traumaBay.occupied / resources.beds.traumaBay.total) * 100}%` }}
                      />
                    </div>
                  </div>

                  <div>
                    <div className="flex justify-between text-xs mb-1">
                      <span className="text-slate-400">ICU Ventilator Beds:</span>
                      <span className="font-bold text-slate-200">{resources.beds.icuBeds.available} of {resources.beds.icuBeds.total} Free</span>
                    </div>
                    <div className="w-full h-2 rounded-full bg-slate-800 overflow-hidden">
                      <div
                        className="h-full bg-amber-500 rounded-full"
                        style={{ width: `${(resources.beds.icuBeds.occupied / resources.beds.icuBeds.total) * 100}%` }}
                      />
                    </div>
                  </div>

                  <div>
                    <div className="flex justify-between text-xs mb-1">
                      <span className="text-slate-400">Emergency Observation:</span>
                      <span className="font-bold text-slate-200">{resources.beds.emergencyWard.available} of {resources.beds.emergencyWard.total} Free</span>
                    </div>
                    <div className="w-full h-2 rounded-full bg-slate-800 overflow-hidden">
                      <div
                        className="h-full bg-emerald-500 rounded-full"
                        style={{ width: `${(resources.beds.emergencyWard.occupied / resources.beds.emergencyWard.total) * 100}%` }}
                      />
                    </div>
                  </div>
                </div>
              </div>

              {/* Medical Oxygen Supply */}
              <div className="p-4 rounded-xl bg-slate-950/60 border border-slate-800">
                <div className="flex items-center justify-between mb-3">
                  <div className="flex items-center gap-2">
                    <Wind className="w-4 h-4 text-cyan-400" />
                    <h4 className="text-xs font-bold uppercase tracking-wider text-slate-200">Medical Oxygen Telemetry</h4>
                  </div>
                  <span className="text-[10px] font-bold px-2 py-0.5 rounded bg-cyan-950 text-cyan-300 border border-cyan-800 font-mono">
                    {resources.oxygen.status}
                  </span>
                </div>

                <div className="grid grid-cols-2 gap-3 mb-2">
                  <div className="bg-navy-900 p-3 rounded-lg border border-slate-800">
                    <span className="text-[10px] text-slate-400 block font-mono">CENTRAL TANK</span>
                    <span className="text-xl font-extrabold text-cyan-400">{resources.oxygen.tankPercentage}%</span>
                    <span className="text-[10px] text-slate-500 block font-mono">{resources.oxygen.pressureBar} bar pressure</span>
                  </div>
                  <div className="bg-navy-900 p-3 rounded-lg border border-slate-800">
                    <span className="text-[10px] text-slate-400 block font-mono">PORTABLE CYLINDERS</span>
                    <span className="text-xl font-extrabold text-white">{resources.oxygen.portableCylindersAvailable}</span>
                    <span className="text-[10px] text-emerald-400 block font-mono">Ready for Dispatch</span>
                  </div>
                </div>
              </div>

              {/* Blood Bank Units */}
              <div className="p-4 rounded-xl bg-slate-950/60 border border-slate-800">
                <div className="flex items-center justify-between mb-2">
                  <div className="flex items-center gap-2">
                    <Droplet className="w-4 h-4 text-rose-500" />
                    <h4 className="text-xs font-bold uppercase tracking-wider text-slate-200">Emergency Blood Bank</h4>
                  </div>
                </div>
                <div className="grid grid-cols-4 gap-2">
                  {Object.entries(resources.bloodBankUnits).map(([bg, units]) => (
                    <div key={bg} className="p-2 rounded-lg bg-navy-900 border border-slate-800 text-center font-mono">
                      <div className="text-xs font-bold text-rose-400">{bg}</div>
                      <div className="text-sm font-extrabold text-white">{units} <span className="text-[9px] font-normal text-slate-400">u</span></div>
                    </div>
                  ))}
                </div>
              </div>

              {/* Active Ambulance Fleet */}
              <div className="p-4 rounded-xl bg-slate-950/60 border border-slate-800">
                <div className="flex items-center justify-between mb-3">
                  <div className="flex items-center gap-2">
                    <Ambulance className="w-4 h-4 text-emerald-400" />
                    <h4 className="text-xs font-bold uppercase tracking-wider text-slate-200">Ambulance Fleet Status</h4>
                  </div>
                </div>
                <div className="space-y-2.5">
                  {resources.ambulances.map(amb => (
                    <div key={amb.id} className="p-2.5 rounded-lg bg-navy-900 border border-slate-800 text-xs flex items-center justify-between">
                      <div>
                        <div className="flex items-center gap-2">
                          <span className="font-bold text-white font-mono">{amb.id}</span>
                          <span className={`text-[10px] font-bold px-1.5 py-0.2 rounded ${
                            amb.status === 'AVAILABLE' ? 'bg-emerald-950 text-emerald-400' : 'bg-blue-950 text-blue-400'
                          }`}>
                            {amb.status}
                          </span>
                        </div>
                        <div className="text-slate-400 text-[11px] mt-0.5">{amb.type} • Driver: {amb.driver}</div>
                      </div>
                      <div className="text-right font-mono text-[11px]">
                        <span className="text-slate-400">Fuel: </span>
                        <strong className="text-emerald-400">{amb.fuelPercent}%</strong>
                      </div>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* ========================================================================= */}
      {/* 5. MODAL: RAW DELIMITED SMS TELEMETRY SIMULATOR                            */}
      {/* ========================================================================= */}
      {isSmsSimulatorOpen && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 backdrop-blur-sm p-4">
          <div className="w-full max-w-lg bg-navy-900 border border-slate-700 rounded-2xl shadow-2xl overflow-hidden animate-in fade-in zoom-in-95 duration-150">
            
            {/* Header */}
            <div className="px-6 py-4 bg-navy-950/80 border-b border-slate-800 flex items-center justify-between">
              <div className="flex items-center gap-2.5">
                <div className="w-8 h-8 rounded-lg bg-amber-600/20 border border-amber-500/40 flex items-center justify-center text-amber-400">
                  <Radio className="w-4 h-4" />
                </div>
                <div>
                  <h3 className="text-base font-bold text-white font-display">GSM Gateway Inbound SMS Simulator</h3>
                  <p className="text-xs text-slate-400">Simulate raw telemetry delivered from rural field devices</p>
                </div>
              </div>
              <button
                onClick={() => setIsSmsSimulatorOpen(false)}
                className="p-1 rounded-lg text-slate-400 hover:text-white hover:bg-slate-800"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {/* Form */}
            <form onSubmit={handleSimulateInboundSms} className="p-6 space-y-4">
              
              {/* Quick Presets */}
              <div>
                <label className="block text-xs font-bold uppercase tracking-wider text-slate-300 mb-1.5">
                  Load Pre-Baked Scenarios
                </label>
                <div className="flex flex-wrap gap-1.5">
                  <button
                    type="button"
                    onClick={() => loadSimulatorPreset('SNAKEBITE')}
                    className="px-2.5 py-1 rounded bg-red-950 text-red-300 border border-red-800 text-xs font-semibold hover:bg-red-900"
                  >
                    🐍 Snakebite (RED)
                  </button>
                  <button
                    type="button"
                    onClick={() => loadSimulatorPreset('CARDIAC')}
                    className="px-2.5 py-1 rounded bg-red-950 text-red-300 border border-red-800 text-xs font-semibold hover:bg-red-900"
                  >
                    ❤️ Cardiac (RED)
                  </button>
                  <button
                    type="button"
                    onClick={() => loadSimulatorPreset('FRACTURE')}
                    className="px-2.5 py-1 rounded bg-amber-950 text-amber-300 border border-amber-800 text-xs font-semibold hover:bg-amber-900"
                  >
                    🦴 Fracture (YELLOW)
                  </button>
                  <button
                    type="button"
                    onClick={() => loadSimulatorPreset('PREGNANCY')}
                    className="px-2.5 py-1 rounded bg-amber-950 text-amber-300 border border-amber-800 text-xs font-semibold hover:bg-amber-900"
                  >
                    🤰 Labor (YELLOW)
                  </button>
                  <button
                    type="button"
                    onClick={() => loadSimulatorPreset('FEVER')}
                    className="px-2.5 py-1 rounded bg-emerald-950 text-emerald-300 border border-emerald-800 text-xs font-semibold hover:bg-emerald-900"
                  >
                    🌡️ Fever (GREEN)
                  </button>
                </div>
              </div>

              {/* Raw Delimited Text Payload */}
              <div>
                <label className="block text-xs font-bold uppercase tracking-wider text-slate-300 mb-1.5">
                  Raw SMS Telemetry Payload
                </label>
                <textarea
                  rows={3}
                  value={rawSmsInput}
                  onChange={(e) => setRawSmsInput(e.target.value)}
                  className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-800 text-xs font-mono text-emerald-400 focus:outline-none focus:border-blue-500 leading-relaxed"
                  placeholder="EMERG|SNAKEBITE|LAT:17.3850|LON:78.4867|BG:O+|NAME:Ramesh|ID:9842"
                />
                <p className="text-[11px] text-slate-400 mt-1 font-mono">
                  Format: EMERG|&lt;TYPE&gt;|LAT:&lt;lat&gt;|LON:&lt;lon&gt;|BG:&lt;blood&gt;|NAME:&lt;name&gt;|ID:&lt;id&gt;
                </p>
              </div>

              {/* Sender Phone Number */}
              <div>
                <label className="block text-xs font-bold uppercase tracking-wider text-slate-300 mb-1.5">
                  Caller / Modem Mobile Number
                </label>
                <input
                  type="text"
                  value={simSenderPhone}
                  onChange={(e) => setSimSenderPhone(e.target.value)}
                  className="w-full px-3 py-2 rounded-lg bg-slate-950 border border-slate-800 text-xs font-mono text-slate-200 focus:outline-none focus:border-blue-500"
                />
              </div>

              {/* Action Buttons */}
              <div className="flex items-center gap-3 pt-2">
                <button
                  type="button"
                  onClick={() => setIsSmsSimulatorOpen(false)}
                  className="flex-1 py-2.5 rounded-xl border border-slate-700 bg-slate-800 hover:bg-slate-700 text-slate-300 font-semibold text-xs transition-colors"
                >
                  Close
                </button>
                <button
                  type="submit"
                  disabled={isSimulatingSms}
                  className="flex-1 py-2.5 rounded-xl bg-gradient-to-r from-amber-600 to-orange-600 hover:from-amber-500 hover:to-orange-500 text-white font-bold text-xs shadow-lg shadow-amber-600/30 flex items-center justify-center gap-2 transition-all cursor-pointer disabled:opacity-50"
                >
                  {isSimulatingSms ? (
                    <>
                      <RefreshCw className="w-3.5 h-3.5 animate-spin" />
                      <span>Transmitting Telemetry...</span>
                    </>
                  ) : (
                    <>
                      <Send className="w-3.5 h-3.5" />
                      <span>Post Inbound SMS</span>
                    </>
                  )}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

    </div>
  );
}
