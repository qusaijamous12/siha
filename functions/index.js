import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { error as logError } from 'firebase-functions/logger';

initializeApp();
const auth = getAuth();
const db = getFirestore();
const specialties = new Set(['family', 'cardiology', 'dermatology', 'physiotherapy']);
const callableOptions = { region: 'us-central1', maxInstances: 5 };

function requireAdmin(request) {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in first.');
  if (request.auth.token.admin !== true) {
    throw new HttpsError('permission-denied', 'An administrator account is required.');
  }
}

function text(input, label, max, required = true) {
  if (typeof input !== 'string') throw new HttpsError('invalid-argument', `Enter ${label}.`);
  const value = input.trim();
  if (value.length > max || (required && !value)) {
    throw new HttpsError('invalid-argument', `Check ${label} (maximum ${max} characters).`);
  }
  return value;
}

function doctorInput(data) {
  if (!data || typeof data !== 'object') throw new HttpsError('invalid-argument', 'Enter doctor details.');
  const name = text(data.name, 'the full name', 120);
  const email = text(data.email, 'the email address', 254).toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/u.test(email)) {
    throw new HttpsError('invalid-argument', 'Enter a valid email address.');
  }
  const { password, specialty, slotMinutesUtc } = data;
  if (typeof password !== 'string' || password.length < 12 || password.length > 128 || !password.trim()) {
    throw new HttpsError('invalid-argument', 'Use a temporary password of 12 to 128 characters.');
  }
  if (!specialties.has(specialty)) throw new HttpsError('invalid-argument', 'Choose a specialty.');
  if (!Array.isArray(slotMinutesUtc) || !slotMinutesUtc.length || slotMinutesUtc.length > 48 ||
      slotMinutesUtc.some((slot) => !Number.isInteger(slot) || slot < 0 || slot >= 1440) ||
      new Set(slotMinutesUtc).size !== slotMinutesUtc.length) {
    throw new HttpsError('invalid-argument', 'Enter 1 to 48 distinct daily appointment times.');
  }
  return {
    email, password,
    profile: {
      name, specialty,
      clinic: text(data.clinic, 'the clinic name', 200),
      bio: text(data.bio, 'a short bio', 2000, false),
      slotMinutesUtc: [...slotMinutesUtc].sort((a, b) => a - b),
    },
  };
}

export const createDoctor = onCall(callableOptions, async (request) => {
  requireAdmin(request);
  const { email, password, profile } = doctorInput(request.data);
  let doctor;
  try {
    doctor = await auth.createUser({ email, password, displayName: profile.name, disabled: true });
  } catch (error) {
    if (error.code === 'auth/email-already-exists') {
      throw new HttpsError('already-exists', 'An account already uses this email address.');
    }
    if (['auth/invalid-email', 'auth/invalid-password', 'auth/invalid-display-name'].includes(error.code)) {
      throw new HttpsError('invalid-argument', 'Check the doctor’s name, email, and temporary password.');
    }
    logError('Auth could not create the doctor identity', { code: error.code });
    throw new HttpsError('internal', 'Could not create the doctor account.');
  }

  const account = db.collection('accounts').doc(doctor.uid);
  const directory = db.collection('doctors').doc(doctor.uid);
  try {
    await db.batch()
      .create(account, { name: profile.name, role: 'doctor' })
      .create(directory, profile)
      .commit();
    await auth.updateUser(doctor.uid, { disabled: false });
    return { uid: doctor.uid };
  } catch (error) {
    logError('Doctor provisioning failed', { uid: doctor.uid, code: error.code });
    // Keep the disabled Auth record as a reservation if Firestore cleanup fails.
    try {
      await db.batch().delete(directory).delete(account).commit();
      await auth.deleteUser(doctor.uid);
    } catch (cleanup) {
      logError('Doctor provisioning cleanup requires attention', { uid: doctor.uid, code: cleanup.code });
    }
    throw new HttpsError('internal', 'Could not finish creating the doctor account.');
  }
});

export const getAccountIdentity = onCall(callableOptions, async (request) => {
  requireAdmin(request);
  const uid = text(request.data?.uid, 'an account ID', 128);
  if (uid.includes('/')) throw new HttpsError('invalid-argument', 'Enter a valid account ID.');
  try {
    const user = await auth.getUser(uid);
    return { email: user.email ?? null, disabled: user.disabled };
  } catch (error) {
    if (error.code === 'auth/user-not-found') {
      throw new HttpsError('not-found', 'The sign-in account could not be found.');
    }
    logError('Could not retrieve account identity', { code: error.code });
    throw new HttpsError('internal', 'Could not load sign-in details.');
  }
});
