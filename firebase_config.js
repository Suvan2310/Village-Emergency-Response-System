const admin = require('firebase-admin');
const path = require('path');
const fs = require('fs');

let db;
let auth;
let messaging;
let isMock = false;

try {
  // Look for service account json or initialize with defaults
  const serviceAccountPath = process.env.FIREBASE_SERVICE_ACCOUNT_PATH || 
    path.join(__dirname, '../../serviceAccountKey.json');

  if (fs.existsSync(serviceAccountPath)) {
    const serviceAccount = require(serviceAccountPath);
    admin.initializeApp({
      credential: admin.credential.cert(serviceAccount),
      databaseURL: process.env.FIREBASE_DATABASE_URL
    });
    db = admin.firestore();
    auth = admin.auth();
    messaging = admin.messaging();
    console.log('Firebase Admin SDK initialized successfully.');
  } else {
    throw new Error('serviceAccountKey.json file not found, falling back to mock adapter.');
  }
} catch (error) {
  console.warn('WARNING: Initializing Mock Firebase Adapter:', error.message);
  isMock = true;

  // Simple in-memory mock Firestore for local running without setup
  const mockStorage = {
    emergencies: {},
    users: {},
    hospitals: {},
    ambulances: {}
  };

  db = {
    collection: (name) => {
      if (!mockStorage[name]) mockStorage[name] = {};
      return {
        doc: (id) => {
          const docId = id || Math.random().toString(36).substring(7);
          return {
            set: async (data) => {
              mockStorage[name][docId] = { ...data, id: docId };
              return { id: docId };
            },
            get: async () => {
              const data = mockStorage[name][docId];
              return {
                exists: !!data,
                data: () => data
              };
            },
            update: async (data) => {
              if (mockStorage[name][docId]) {
                mockStorage[name][docId] = { ...mockStorage[name][docId], ...data };
              }
              return true;
            }
          };
        },
        add: async (data) => {
          const docId = Math.random().toString(36).substring(7);
          mockStorage[name][docId] = { ...data, id: docId };
          return { id: docId };
        },
        get: async () => {
          const docs = Object.values(mockStorage[name]).map(d => ({
            id: d.id,
            data: () => d
          }));
          return {
            docs,
            forEach: (cb) => docs.forEach(cb)
          };
        },
        where: function() { return this; }, // simple chains
        orderBy: function() { return this; }
      };
    }
  };

  auth = {
    createUser: async (user) => ({ uid: 'mock_uid_' + Math.random().toString(36).substring(5) }),
    getUser: async (uid) => ({ uid, email: 'mock@example.com' })
  };

  messaging = {
    send: async (msg) => {
      console.log('Mock FCM message dispatched:', JSON.stringify(msg, null, 2));
      return 'mock_message_id';
    }
  };
}

module.exports = {
  db,
  auth,
  messaging,
  isMock
};
