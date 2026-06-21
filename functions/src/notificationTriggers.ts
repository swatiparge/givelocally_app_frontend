/**
 * Firestore Triggers for Notifications
 *
 * Triggers:
 *  1. donations/onCreate  → notify nearby users (new item listed)
 *  2. donations/onUpdate  → notify donor when item reserved; notify reserver on pickup ready
 *  3. chats/{id}/messages/onCreate → notify chat recipient
 *  4. itemRequests/onCreate → notify nearby donors
 */

import * as functions from "firebase-functions/v2";
import * as admin from "firebase-admin";
import {db} from "./config/firebase";
import {sendNotification, persistNotification} from "./notifications";

const REGION = "asia-southeast1";

// ─────────────────────────────────────────────
// 1. New donation listed → notify nearby users
// ─────────────────────────────────────────────
export const onDonationCreated = functions.firestore.onDocumentCreated(
  {document: "donations/{donationId}", region: REGION},
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const donation = snap.data();
    const donationId = event.params.donationId;
    const donorId: string = donation.donorId ?? donation.userId ?? "";
    const category: string = donation.category ?? "item";
    const title: string = donation.title ?? "New donation";
    const status: string = donation.status ?? "active";

    // Skip non-active and blood (blood goes through admin approval)
    if (status !== "active" || category === "blood") return;

    // Get location
    const location = donation.location;
    let lat: number | null = null;
    let lng: number | null = null;
    if (location instanceof admin.firestore.GeoPoint) {
      lat = location.latitude;
      lng = location.longitude;
    } else if (location?.latitude && location?.longitude) {
      lat = location.latitude;
      lng = location.longitude;
    }

    if (!lat || !lng) {
      console.log(`Donation ${donationId} has no location, skipping nearby notify`);
      return;
    }

    // Bounding box ~5km
    const kmPerDeg = 111;
    const radius = 5;
    const minLat = lat - radius / kmPerDeg;
    const maxLat = lat + radius / kmPerDeg;

    const usersSnap = await db
      .collection("users")
      .where("latitude", ">=", minLat)
      .where("latitude", "<=", maxLat)
      .limit(100)
      .get();

    const kmPerDegLng = kmPerDeg * Math.cos((lat * Math.PI) / 180);
    const minLng = lng - radius / kmPerDegLng;
    const maxLng = lng + radius / kmPerDegLng;

    const categoryLabel =
      category === "food"
        ? "🍱 Food"
        : category === "appliances"
        ? "📦 Appliance"
        : category === "stationery"
        ? "📚 Stationery"
        : "🎁 Item";

    const promises: Promise<void>[] = [];

    for (const userDoc of usersSnap.docs) {
      const userId = userDoc.id;
      if (userId === donorId) continue;

      const userData = userDoc.data();
      const userLng: number = userData.longitude ?? 0;
      if (userLng < minLng || userLng > maxLng) continue;
      if (!userData.fcm_tokens?.length) continue;

      const notifData: Record<string, string> = {
        type: "donation_listed",
        donationId,
        donorId,
        title,
        category,
      };

      promises.push(
        sendNotification(userId, {
          title: `${categoryLabel} available nearby!`,
          body: title,
          data: notifData,
        }),
        persistNotification(userId, notifData)
      );
    }

    await Promise.all(promises);
    console.log(`onDonationCreated: notified ${promises.length / 2} users for ${donationId}`);
  }
);

// ─────────────────────────────────────────────────────
// 2. Donation status change → notify relevant parties
// ─────────────────────────────────────────────────────
export const onDonationUpdated = functions.firestore.onDocumentUpdated(
  {document: "donations/{donationId}", region: REGION},
  async (event) => {
    const before = event.data?.before?.data();
    const after = event.data?.after?.data();
    if (!before || !after) return;

    const donationId = event.params.donationId;
    const prevStatus: string = before.status ?? "";
    const newStatus: string = after.status ?? "";
    const donorId: string = after.donorId ?? after.userId ?? "";
    const reservedBy: string = after.reserved_by ?? after.reservedBy ?? "";
    const itemTitle: string = after.title ?? "Item";

    if (prevStatus === newStatus) return;

    // Item reserved → tell the donor
    if (newStatus === "reserved" && donorId) {
      const reserver = reservedBy
        ? await db.collection("users").doc(reservedBy).get()
        : null;
      const reserverName: string =
        reserver?.data()?.name ?? "Someone";

      const notifData: Record<string, string> = {
        type: "reservation",
        donationId,
        reservedBy,
        title: itemTitle,
      };

      await Promise.all([
        sendNotification(donorId, {
          title: "Your item was reserved! 🎉",
          body: `${reserverName} reserved your "${itemTitle}"`,
          data: notifData,
        }),
        persistNotification(donorId, notifData),
      ]);
    }

    // Pickup completed → tell both parties
    if (newStatus === "completed") {
      const notifDonor: Record<string, string> = {
        type: "pickup_complete",
        donationId,
        title: itemTitle,
      };
      const notifReceiver: Record<string, string> = {
        type: "received_item",
        donationId,
        title: itemTitle,
      };

      const ps: Promise<void>[] = [];
      if (donorId) {
        ps.push(
          sendNotification(donorId, {
            title: "Pickup complete! ✅",
            body: `"${itemTitle}" has been picked up. Thanks for donating!`,
            data: notifDonor,
          }),
          persistNotification(donorId, notifDonor)
        );
      }
      if (reservedBy) {
        ps.push(
          sendNotification(reservedBy, {
            title: "Item received! 🙌",
            body: `You've received "${itemTitle}". Enjoy!`,
            data: notifReceiver,
          }),
          persistNotification(reservedBy, notifReceiver)
        );
      }
      await Promise.all(ps);
    }

    // Blood request approved → notify requester
    if (
      after.category === "blood" &&
      before.verification_status !== "approved" &&
      after.verification_status === "approved" &&
      donorId
    ) {
      const notifData: Record<string, string> = {
        type: "blood_approved",
        donationId,
        title: itemTitle,
      };
      await Promise.all([
        sendNotification(donorId, {
          title: "Blood request approved ✅",
          body: "Your blood request is now live and visible to nearby donors.",
          data: notifData,
        }),
        persistNotification(donorId, notifData),
      ]);
    }
  }
);

// ─────────────────────────────────────────────────────
// 3. New chat message → notify recipient
// ─────────────────────────────────────────────────────
export const onChatMessageCreated = functions.firestore.onDocumentCreated(
  {document: "chats/{chatId}/messages/{messageId}", region: REGION},
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const message = snap.data();
    const chatId = event.params.chatId;
    const senderId: string = message.senderId ?? message.sender_id ?? "";
    const text: string = message.text ?? message.content ?? message.message ?? "";

    if (!senderId || !text) return;

    // Get the chat document to find the other participant
    const chatDoc = await db.collection("chats").doc(chatId).get();
    const chatData = chatDoc.data();
    if (!chatData) return;

    const participants: string[] = chatData.participants ?? [];
    const recipientId = participants.find((id) => id !== senderId);
    if (!recipientId) return;

    // Get sender name
    const senderDoc = await db.collection("users").doc(senderId).get();
    const senderName: string = senderDoc.data()?.name ?? "Someone";

    const donationId: string = chatData.donationId ?? chatData.donation_id ?? "";
    const itemName: string = chatData.itemName ?? chatData.item_name ?? "Item";

    const notifData: Record<string, string> = {
      type: "chat",
      donationId,
      senderId,
      senderName,
      itemName,
      chatId,
    };

    await Promise.all([
      sendNotification(recipientId, {
        title: `${senderName}`,
        body: text.length > 80 ? text.substring(0, 80) + "…" : text,
        data: notifData,
      }),
      persistNotification(recipientId, notifData),
    ]);

    console.log(`onChatMessageCreated: notified ${recipientId} of message in chat ${chatId}`);
  }
);

// ─────────────────────────────────────────────────────
// 4. Item request posted → notify nearby users who might have it
// ─────────────────────────────────────────────────────
export const onItemRequestCreated = functions.firestore.onDocumentCreated(
  {document: "itemRequests/{requestId}", region: REGION},
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const request = snap.data();
    const requestId = event.params.requestId;
    const requesterId: string = request.userId ?? request.requesterId ?? "";
    const itemName: string = request.item_name ?? request.itemName ?? request.title ?? "Item";
    const category: string = request.category ?? "item";

    // Get requester location
    let lat: number | null = null;
    let lng: number | null = null;

    if (requesterId) {
      const requesterDoc = await db.collection("users").doc(requesterId).get();
      const requesterData = requesterDoc.data();
      lat = requesterData?.latitude ?? null;
      lng = requesterData?.longitude ?? null;
    }

    if (!lat || !lng) return;

    const kmPerDeg = 111;
    const radius = 10; // wider radius — donors may be further away
    const minLat = lat - radius / kmPerDeg;
    const maxLat = lat + radius / kmPerDeg;
    const kmPerDegLng = kmPerDeg * Math.cos((lat * Math.PI) / 180);
    const minLng = lng - radius / kmPerDegLng;
    const maxLng = lng + radius / kmPerDegLng;

    const usersSnap = await db
      .collection("users")
      .where("latitude", ">=", minLat)
      .where("latitude", "<=", maxLat)
      .limit(100)
      .get();

    const notifData: Record<string, string> = {
      type: "item_request",
      requestId,
      requesterId,
      itemName,
      category,
    };

    const promises: Promise<void>[] = [];

    for (const userDoc of usersSnap.docs) {
      const userId = userDoc.id;
      if (userId === requesterId) continue;
      const userData = userDoc.data();
      const userLng: number = userData.longitude ?? 0;
      if (userLng < minLng || userLng > maxLng) continue;
      if (!userData.fcm_tokens?.length) continue;

      promises.push(
        sendNotification(userId, {
          title: "Someone nearby needs your help! 🙏",
          body: `Looking for: ${itemName}`,
          data: notifData,
        }),
        persistNotification(userId, notifData)
      );
    }

    await Promise.all(promises);
    console.log(`onItemRequestCreated: notified ${promises.length / 2} users for request ${requestId}`);
  }
);
