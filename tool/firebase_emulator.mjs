import assert from 'node:assert/strict';

const project = 'demo-saha';
const authRoot = 'http://127.0.0.1:9099';
const database = `projects/${project}/databases/(default)`;
const storeRoot = `http://127.0.0.1:8080/v1/${database}/documents`;
const owner = 'owner'; // Special credential accepted by the local emulator.

async function request(url, { token, body, method = body ? 'POST' : 'GET' } = {}) {
  const response = await fetch(url, {
    method,
    headers: {
      ...(token && { Authorization: `Bearer ${token}` }),
      ...(body && { 'Content-Type': 'application/json' }),
    },
    body: body && JSON.stringify(body),
  });
  const data = await response.json();
  if (response.ok) return data;
  const error = new Error(data.error?.message ?? response.statusText);
  error.status = response.status;
  throw error;
}

function auth(action, credentials) {
  return request(`${authRoot}/identitytoolkit.googleapis.com/v1/accounts:${action}?key=demo-saha-api-key`, {
    body: { ...credentials, returnSecureToken: true },
  });
}

function value(data) {
  if (data === null) return { nullValue: null };
  if (data instanceof Date) return { timestampValue: data.toISOString() };
  if (Array.isArray(data)) return { arrayValue: data.length ? { values: data.map(value) } : {} };
  if (typeof data === 'object') return { mapValue: { fields: fields(data) } };
  if (typeof data === 'boolean') return { booleanValue: data };
  if (typeof data === 'number') return { integerValue: String(data) };
  return { stringValue: data };
}

function fields(data) {
  return Object.fromEntries(Object.entries(data).map(([key, item]) => [key, value(item)]));
}

function put(path, data, timestamps = []) {
  return {
    update: { name: `${database}/documents/${path}`, fields: fields(data) },
    updateTransforms: timestamps.map((fieldPath) => ({
      fieldPath,
      setToServerValue: 'REQUEST_TIME',
    })),
  };
}

function remove(path) {
  return { delete: `${database}/documents/${path}` };
}

function commit(token, ...writes) {
  return request(`${storeRoot}:commit`, { token, body: { writes } });
}

function read(path, token) {
  return request(`${storeRoot}/${path}`, { token });
}

async function query(collection, fieldPath, id, token) {
  const rows = await request(`${storeRoot}:runQuery`, {
    token,
    body: {
      structuredQuery: {
        from: [{ collectionId: collection }],
        where: {
          fieldFilter: {
            field: { fieldPath },
            op: 'EQUAL',
            value: value(id),
          },
        },
      },
    },
  });
  return rows.filter((row) => row.document).map((row) => row.document);
}

const doctorName = 'Dr. Sam Haddad';
const doctorCredentials = {
  email: 'doctor@saha.test',
  password: 'SahaDoctorTest123!',
};
const specialty = 'family';
const slotMinutesUtc = [390, 540, 690];

async function seedDoctor(credentials, name = doctorName) {
  let identity;
  try {
    identity = await auth('signUp', credentials);
  } catch (error) {
    if (!error.message.includes('EMAIL_EXISTS')) throw error;
    const existing = await auth('signInWithPassword', credentials);
    const profile = await read(`accounts/${existing.localId}`, owner);
    assert.equal(profile.fields.role.stringValue, 'doctor');
    await read(`doctors/${existing.localId}`, owner);
    return existing;
  }
  try {
    await commit(
      owner,
      put(`accounts/${identity.localId}`, { name, role: 'doctor' }),
      put(`doctors/${identity.localId}`, {
        name,
        clinic: 'Saha Clinic',
        bio: 'Family medicine doctor for local testing.',
        specialty,
        slotMinutesUtc,
      }),
    );
  } catch (error) {
    await auth('delete', { idToken: identity.idToken });
    throw error;
  }
  return identity;
}

async function smoke(adminToken) {
  const suffix = Date.now().toString(36);
  const smokeDoctor = `Dr. Smoke Test ${suffix}`;
  const credentials = { email: `patient-${suffix}@saha.test`, password: 'SahaPatientTest123!' };
  const outsiderCredentials = { ...credentials, email: `other-${suffix}@saha.test` };
  const [patient, outsider, doctorAccount] = await Promise.all([
    auth('signUp', credentials),
    auth('signUp', outsiderCredentials),
    seedDoctor({ ...doctorCredentials, email: `doctor-${suffix}@saha.test` }, smokeDoctor),
  ]);
  const names = ['Test Patient', 'Another Patient'];
  const [patientId, outsiderId, doctorId] = [patient, outsider, doctorAccount].map((account) => account.localId);
  const [patientToken, outsiderToken, doctorToken] = [patient, outsider, doctorAccount].map((account) => account.idToken);
  const profile = `accounts/${patientId}`;
  const denied = { status: 403 };
  await assert.rejects(commit(patientToken, put(profile, { name: names[0], role: 'doctor' })), denied);
  await commit(patientToken, put(profile, { name: names[0], role: 'user' }));
  await commit(outsiderToken, put(`accounts/${outsiderId}`, { name: names[1], role: 'user' }));
  await assert.rejects(commit(patientToken, put(profile, { name: names[0], role: 'doctor' })), denied);
  await assert.rejects(auth('signInWithPassword', { ...credentials, password: 'wrong-password' }), { status: 400 });
  const session = await auth('signInWithPassword', credentials);
  assert.equal((await read(profile, session.idToken)).fields.role.stringValue, 'user');
  const doctorSession = await auth('signInWithPassword', {
    ...doctorCredentials, email: `doctor-${suffix}@saha.test`,
  });
  assert.equal((await read(`accounts/${doctorId}`, doctorSession.idToken)).fields.role.stringValue, 'doctor');
  await read(`doctors/${doctorId}`, patientToken);

  const record = `${profile}/healthRecords/medicine`;
  const history = `${profile}/checkIns/history`;
  const healthRecord = {
    kind: 'medicine', name: 'Test medicine', details: 'Test instructions',
    reminder: { minuteOfDay: 540, action: '' },
    completed: { '2026-11-28': true },
  };
  const checkIn = {
    conditions: ['diabetes', 'hypertension'],
    glucose: { beforeMeal: [{ value: 100, at: Date.now(), sample: false }], twoHoursAfterMeal: [] },
    pressure: [{ systolic: 120, diastolic: 80, at: Date.now(), sample: false }],
  };
  await commit(patientToken, put(record, healthRecord), put(history, checkIn));
  assert.deepEqual((await read(record, patientToken)).fields, fields(healthRecord));
  assert.deepEqual((await read(history, patientToken)).fields, fields(checkIn));
  for (const token of [outsiderToken, doctorToken]) {
    await assert.rejects(read(record, token), denied);
    await assert.rejects(read(history, token), denied);
  }
  if (adminToken) {
    await read(profile, adminToken);
    await read(record, adminToken);
    await read(history, adminToken);
    await assert.rejects(commit(adminToken, put(record, healthRecord)), denied);
  }
  await commit(patientToken, remove(record));

  const time = new Date();
  time.setUTCDate(time.getUTCDate() + 1);
  time.setUTCHours(6, 30, 0, 0);
  const minute = time.getTime() / 60000;
  const slot = `doctors/${doctorId}/bookedSlots/${minute}`;
  const visit = `appointments/${doctorId}:${minute}`;
  const booking = (id, name) => ({
    doctorId, doctorName: smokeDoctor, specialty, patientId: id, patientName: name, time,
  });
  await assert.rejects(commit(patientToken, put(visit, booking(patientId, names[0]))), denied);
  await assert.rejects(commit(patientToken, put(slot, { time })), denied);
  const results = await Promise.allSettled([
    commit(patientToken, put(slot, { time }), put(visit, booking(patientId, names[0]))),
    commit(outsiderToken, put(slot, { time }), put(visit, booking(outsiderId, names[1]))),
  ]);
  assert.equal(results.filter((result) => result.status === 'fulfilled').length, 1);
  assert.equal(results.find((result) => result.status === 'rejected').reason.status, 403);
  const winnerIsPatient = results[0].status === 'fulfilled';
  const winner = winnerIsPatient ? patientToken : outsiderToken;
  const loser = winnerIsPatient ? outsiderToken : patientToken;
  await read(slot, loser);
  await read(visit, winner);
  if (adminToken) await read(visit, adminToken);
  await assert.rejects(read(visit, loser), denied);
  assert.equal((await query('appointments', 'doctorId', doctorId, doctorToken)).length, 1);
  assert.equal((await query('appointments', 'patientId', winnerIsPatient ? patientId : outsiderId, winner)).length, 1);
  await assert.rejects(commit(loser, remove(slot), remove(visit)), denied);
  await commit(doctorToken, remove(slot), remove(visit));
  await commit(patientToken, put(slot, { time }), put(visit, booking(patientId, names[0])));
  await commit(patientToken, remove(slot), remove(visit));

  const thread = `threads/${doctorId}:${patientId}`;
  const send = (token, fromPatient, messageId, text) => {
    const lastMessage = { text, fromPatient };
    return commit(
      token,
      put(thread, {
        doctorId, doctorName: smokeDoctor, patientId, patientName: names[0], lastMessage, lastMessageId: messageId,
      }, ['lastMessage.sentAt']),
      put(`${thread}/messages/${messageId}`, lastMessage, ['sentAt']),
    );
  };
  await assert.rejects(send(doctorToken, false, 'early', 'Unsolicited message'), denied);
  await assert.rejects(send(patientToken, false, 'forged', 'Forged doctor message'), denied);
  await send(patientToken, true, 'first', 'Test question');
  await send(doctorToken, false, 'second', 'Test reply');
  await assert.rejects(send(outsiderToken, true, 'intruder', 'Other patient'), denied);
  assert.equal((await query('threads', 'doctorId', doctorId, doctorToken)).length, 1);
  assert.equal((await query('threads', 'patientId', patientId, patientToken)).length, 1);
  await assert.rejects(query('threads', 'patientId', patientId, outsiderToken), denied);
  const messages = await read(`${thread}/messages?orderBy=sentAt%20desc&pageSize=100`, patientToken);
  assert.equal(messages.documents[0].fields.text.stringValue, 'Test reply');
  assert.equal(messages.documents[1].fields.text.stringValue, 'Test question');
  await assert.rejects(read(`${thread}/messages/first`, outsiderToken), denied);
  if (adminToken) {
    await read(thread, adminToken);
    await read(`${thread}/messages/first`, adminToken);
  }
  console.log('Passed: sign-up, sign-in, role enforcement, private care data, booking conflict and cancellation, and two-way messaging.');
}

async function adminSmoke() {
  const suffix = Date.now().toString(36);
  const credentials = { email: `admin-test-${suffix}@saha.test`, password: 'AdminSmokeTest123!' };
  const nonAdminCredentials = { ...credentials, email: `regular-test-${suffix}@saha.test` };
  const [adminUser, nonAdmin] = await Promise.all([
    auth('signUp', credentials),
    auth('signUp', nonAdminCredentials),
  ]);
  await request(`${authRoot}/identitytoolkit.googleapis.com/v1/projects/${project}/accounts:update`, {
    token: owner,
    body: { localId: adminUser.localId, customAttributes: JSON.stringify({ admin: true }) },
  });
  const admin = await auth('signInWithPassword', credentials);
  const call = (functionName, token, data) => request(
    `http://127.0.0.1:5001/${project}/us-central1/${functionName}`,
    { token, body: { data } },
  );

  const provision = {
    email: `created-doctor-${suffix}@saha.test`,
    password: 'DoctorSmokeTest123!',
    name: 'Doctor created from admin',
    specialty: 'cardiology',
    clinic: 'Saha Clinic',
    bio: '',
    slotMinutesUtc: [390, 540, 690],
  };
  await commit(nonAdmin.idToken, put(`accounts/${nonAdmin.localId}`, {
    name: 'Regular patient', role: 'user',
  }));
  await assert.rejects(call('createDoctor', null, provision), { status: 401 });
  await assert.rejects(call('createDoctor', nonAdmin.idToken, provision), { status: 403 });
  await assert.rejects(call('getAccountIdentity', nonAdmin.idToken, { uid: admin.localId }), { status: 403 });
  await assert.rejects(call('createDoctor', admin.idToken, {
    ...provision, slotMinutesUtc: [390, 390],
  }), { status: 400 });

  const { result: { uid } } = await call('createDoctor', admin.idToken, provision);
  await assert.rejects(call('createDoctor', admin.idToken, provision), { status: 409 });
  const doctor = await auth('signInWithPassword', { email: provision.email, password: provision.password });
  assert.equal(uid, doctor.localId);
  const profile = await read(`accounts/${uid}`, doctor.idToken);
  assert.equal(profile.fields.role.stringValue, 'doctor');
  const directory = await read(`doctors/${uid}`, nonAdmin.idToken);
  assert.equal(directory.fields.specialty.stringValue, provision.specialty);
  assert.deepEqual((await call('getAccountIdentity', admin.idToken, { uid })).result, {
    email: provision.email, disabled: false,
  });
  await read('accounts', admin.idToken);
  await read('doctors', admin.idToken);
  await read('appointments', admin.idToken);
  await read('threads', admin.idToken);
  await assert.rejects(read('accounts', nonAdmin.idToken), { status: 403 });
  await assert.rejects(commit(admin.idToken, put(`doctors/${uid}`, { name: 'Invalid direct edit' })), { status: 403 });
  await assert.rejects(commit(admin.idToken, put(`accounts/${admin.localId}`, {
    name: 'Admin', role: 'user',
  })), { status: 403 });
  await smoke(admin.idToken);
  console.log('Passed: admin-only doctor creation, duplicate and validation checks, doctor login, admin reads, and blocked direct writes.');
}

async function sparkSmoke() {
  const suffix = Date.now().toString(36);
  const credentials = (role) => ({
    email: `spark-${role}-${suffix}@saha.test`,
    password: 'SparkSmokeTest123!',
  });
  const [administrator, patient, doctorUser] = await Promise.all([
    auth('signUp', credentials('admin')),
    auth('signUp', credentials('patient')),
    auth('signUp', credentials('doctor')),
  ]);
  await request(`${authRoot}/identitytoolkit.googleapis.com/v1/projects/${project}/accounts:update`, {
    token: owner,
    body: { localId: administrator.localId, customAttributes: JSON.stringify({ admin: true }) },
  });
  const admin = await auth('signInWithPassword', credentials('admin'));
  const uid = doctorUser.localId;
  const denied = { status: 403 };
  const proof = `doctorSetups/${uid}`;
  const account = `accounts/${uid}`;
  const directory = `doctors/${uid}`;
  const profileData = { name: 'Spark Doctor', role: 'doctor', email: credentials('doctor').email };
  const directoryData = {
    name: profileData.name, specialty: 'family', clinic: 'Saha Clinic', bio: '', slotMinutesUtc: [390, 540],
  };
  const finalWrites = [put(account, profileData), put(directory, directoryData), remove(proof)];
  await commit(patient.idToken, put(`accounts/${patient.localId}`, { name: 'Spark Patient', role: 'user' }));
  await assert.rejects(commit(admin.idToken, ...finalWrites), denied);
  await assert.rejects(commit(admin.idToken, put(proof, {
    email: profileData.email, adminUid: admin.localId,
  }, ['createdAt'])), denied);
  await assert.rejects(commit(doctorUser.idToken, put(proof, {
    email: credentials('patient').email, adminUid: admin.localId,
  }, ['createdAt'])), denied);
  await commit(doctorUser.idToken, put(proof, {
    email: profileData.email, adminUid: admin.localId,
  }, ['createdAt']));
  await read(proof, doctorUser.idToken);
  await assert.rejects(read(proof, patient.idToken), denied);
  await assert.rejects(commit(doctorUser.idToken, ...finalWrites), denied);
  await assert.rejects(commit(patient.idToken, ...finalWrites), denied);
  await assert.rejects(commit(admin.idToken, put(account, profileData), remove(proof)), denied);
  await assert.rejects(commit(admin.idToken, put(directory, directoryData), remove(proof)), denied);
  await assert.rejects(commit(admin.idToken, put(account, profileData), put(directory, directoryData)), denied);
  await assert.rejects(commit(admin.idToken, put(account, { ...profileData, email: credentials('patient').email }),
      put(directory, directoryData), remove(proof)), denied);
  await assert.rejects(commit(admin.idToken, put(account, profileData),
      put(directory, { ...directoryData, slotMinutesUtc: [390, '540'] }), remove(proof)), denied);
  const fullDay = Array.from({ length: 48 }, (_, index) => index * 30);
  await commit(admin.idToken, put(account, profileData),
      put(directory, { ...directoryData, slotMinutesUtc: fullDay }), remove(proof));
  await assert.rejects(read(proof, doctorUser.idToken), { status: 404 });
  const doctor = await auth('signInWithPassword', credentials('doctor'));
  assert.equal(doctor.localId, uid);
  assert.equal((await read(account, doctor.idToken)).fields.role.stringValue, 'doctor');
  assert.equal((await read(directory, patient.idToken)).fields.name.stringValue, profileData.name);
  await assert.rejects(commit(admin.idToken, put(account, { ...profileData, role: 'user' })), denied);
  console.log('Passed: doctor identity proof, admin-only atomic provisioning, replay rejection, patient isolation, and doctor sign-in.');
}

try {
  const command = process.argv[2];
  if (command === 'smoke') {
    await smoke();
  } else if (command === 'spark-smoke') {
    await sparkSmoke();
  } else if (command === 'admin-smoke') {
    await adminSmoke();
  } else if (command === 'seed-doctor') {
    await seedDoctor(doctorCredentials);
    console.log(`Doctor login: ${doctorCredentials.email} / ${doctorCredentials.password}`);
  } else {
    throw new Error('Use seed-doctor, smoke, admin-smoke, or spark-smoke with the demo-saha Firebase emulators running.');
  }
} catch (error) {
  console.error(error);
  process.exitCode = 1;
}
