const { db } = require('../config/firebase_config');

async function registerUser(req, res) {
  try {
    const { id, name, role, village, phone, email } = req.body;
    
    if (!id || !name || !role || !village) {
      return res.status(400).json({ error: 'Missing registration details' });
    }

    const newUser = {
      id,
      name,
      role,
      village,
      phone: phone || '',
      email: email || '',
      verified: ['Patient', 'Family Member'].includes(role), // ASHA, Volunteers, Ambulance require verification
      createdAt: new Date().toISOString()
    };

    await db.collection('Users').doc(id).set(newUser);
    return res.status(201).json({ message: 'User registered successfully', user: newUser });
  } catch (error) {
    console.error('Register user error:', error);
    return res.status(500).json({ error: 'Internal Server Error registering profile' });
  }
}

async function verifyProfile(req, res) {
  try {
    const { userId } = req.params;
    const { verified } = req.body;

    if (verified === undefined) {
      return res.status(400).json({ error: 'Verified flag required' });
    }

    await db.collection('Users').doc(userId).update({ verified });
    return res.json({ message: `User profile verification set to: ${verified}` });
  } catch (error) {
    console.error('Verify user error:', error);
    return res.status(500).json({ error: 'Internal Server Error verifying profile' });
  }
}

module.exports = {
  registerUser,
  verifyProfile
};
