const admin = require('firebase-admin');

// Set project ID
process.env.GCLOUD_PROJECT = 'givelocally-dev';

if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();

async function checkDb() {
  try {
    console.log("Checking donations collection...");
    const snapshot = await db.collection('donations').limit(30).get();
    console.log(`Found ${snapshot.size} documents.`);
    snapshot.forEach(doc => {
      const data = doc.data();
      console.log(`Document ID: ${doc.id}`);
      console.log(`  title: ${data.title || data.item_name}`);
      console.log(`  category: ${data.category}`);
      console.log(`  status: ${data.status}`);
      console.log(`  isRequest: ${data.isRequest} (type: ${typeof data.isRequest})`);
      console.log(`  is_request: ${data.is_request} (type: ${typeof data.is_request})`);
      console.log(`  keys: ${Object.keys(data).join(', ')}`);
      console.log("-----------------------------------------");
    });
  } catch (e) {
    console.error("Error querying db:", e);
  }
}

checkDb();
