import { randomBytes } from 'node:crypto';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

const [mode, uid] = process.argv.slice(2);
if (mode === '--local' && !uid) {
  process.env.FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099';
  process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';
  initializeApp({ projectId: 'demo-saha' });
  const auth = getAuth();
  const email = 'admin@saha.test';
  let user;
  let password;
  try {
    user = await auth.getUserByEmail(email);
    if (user.customClaims?.admin !== true) {
      throw new Error('This email already belongs to an account without admin access.');
    }
  } catch (error) {
    if (error.code !== 'auth/user-not-found') throw error;
    password = process.env.SIHA_LOCAL_ADMIN_PASSWORD || randomBytes(18).toString('base64url');
    user = await auth.createUser({ email, password, displayName: 'Saha Admin' });
    try {
      await auth.setCustomUserClaims(user.uid, { admin: true });
    } catch (error) {
      await auth.deleteUser(user.uid);
      throw error;
    }
  }
  console.log(`Local admin email: ${email}`);
  if (password && !process.env.SIHA_LOCAL_ADMIN_PASSWORD) console.log(`Password: ${password}`);
  if (!password) console.log('Use the password set when this local admin was created.');
} else if (mode === '--grant' && uid) {
  if (process.env.FIREBASE_AUTH_EMULATOR_HOST || process.env.FIRESTORE_EMULATOR_HOST) {
    throw new Error('Remove emulator environment variables before granting live admin access.');
  }
  initializeApp({ projectId: 'siha-9ff08' });
  const auth = getAuth();
  const user = await auth.getUser(uid);
  if ((await getFirestore().collection('accounts').doc(uid).get()).exists) {
    throw new Error('Create a dedicated Firebase Authentication identity for the administrator.');
  }
  await auth.setCustomUserClaims(uid, { ...user.customClaims, admin: true });
  console.log('Admin access granted. Sign in again to receive the updated permissions.');
} else {
  throw new Error('Usage: node functions/bootstrap-admin.js --local OR --grant <firebase-auth-uid>');
}
