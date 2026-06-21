import * as admin from "firebase-admin";
import {db, messaging} from "./config/firebase";

export interface NotificationPayload {
  title: string;
  body: string;
  data?: Record<string, string>;
}

/**
 * Send FCM notification to a single user.
 * Reads fcm_tokens array from Firestore and removes any stale tokens.
 */
export async function sendNotification(
  userId: string,
  notification: NotificationPayload
): Promise<void> {
  try {
    const userDoc = await db.collection("users").doc(userId).get();
    const userData = userDoc.data();

    if (!userData?.fcm_tokens || userData.fcm_tokens.length === 0) {
      console.log(`No FCM tokens for user ${userId}`);
      return;
    }

    const tokens: string[] = userData.fcm_tokens;

    const message: admin.messaging.MulticastMessage = {
      notification: {
        title: notification.title,
        body: notification.body,
      },
      data: notification.data ?? {},
      tokens,
      android: {
        priority: "high",
        notification: {
          channelId: "high_importance_channel",
          priority: "max",
          defaultSound: true,
          defaultVibrateTimings: true,
        },
      },
      apns: {
        payload: {
          aps: {
            sound: "default",
            badge: 1,
            contentAvailable: true,
          },
        },
      },
    };

    const response = await messaging.sendEachForMulticast(message);

    // Remove invalid/stale tokens
    const staleTokens: string[] = [];
    response.responses.forEach((resp, idx) => {
      if (!resp.success) {
        const code = resp.error?.code ?? "";
        if (
          code === "messaging/invalid-registration-token" ||
          code === "messaging/registration-token-not-registered"
        ) {
          staleTokens.push(tokens[idx]);
        }
      }
    });

    if (staleTokens.length > 0) {
      await db
        .collection("users")
        .doc(userId)
        .update({
          fcm_tokens: admin.firestore.FieldValue.arrayRemove(...staleTokens),
        });
      console.log(`Removed ${staleTokens.length} stale tokens for ${userId}`);
    }

    console.log(
      `Notified ${userId}: ${response.successCount} ok, ${response.failureCount} failed`
    );
  } catch (err) {
    console.error(`sendNotification error for ${userId}:`, err);
  }
}

/**
 * Persist a notification document under users/{userId}/notifications
 * so the Flutter app Firestore stream picks it up.
 */
export async function persistNotification(
  userId: string,
  data: Record<string, string | boolean | admin.firestore.FieldValue>
): Promise<void> {
  try {
    await db
      .collection("users")
      .doc(userId)
      .collection("notifications")
      .add({
        ...data,
        isRead: false,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });
  } catch (err) {
    console.error(`persistNotification error for ${userId}:`, err);
  }
}
