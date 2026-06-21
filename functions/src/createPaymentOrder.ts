/* eslint-disable max-len */
/* eslint-disable @typescript-eslint/no-explicit-any */

import * as functions from "firebase-functions/v2";
import {db} from "./config/firebase";
import Razorpay from "razorpay";

/**
 * Cloud Function: createPaymentOrder
 * Creates a Razorpay order for reservation payment.
 * Called before opening the Razorpay checkout sheet.
 */
export const createPaymentOrder = functions.https.onCall(
  {
    region: "asia-southeast1",
    secrets: ["RAZORPAY_KEY_ID", "RAZORPAY_KEY_SECRET"],
  },
  async (request: functions.https.CallableRequest<{
    donationId: string;
    idempotencyKey: string;
    amount: number;
  }>) => {
    if (!request.auth) {
      throw new functions.https.HttpsError("unauthenticated", "Login required");
    }

    const { donationId, idempotencyKey, amount } = request.data;
    const receiverId = request.auth.uid;

    if (!donationId) {
      throw new functions.https.HttpsError("invalid-argument", "donationId is required");
    }

    console.log(`[createPaymentOrder] Creating order for donation ${donationId}, user ${receiverId}`);

    try {
      // Validate donation exists and is still active
      const donationDoc = await db.collection("donations").doc(donationId).get();
      if (!donationDoc.exists) {
        throw new functions.https.HttpsError("not-found", "Donation not found");
      }

      const donation = donationDoc.data();
      if (!donation) {
        throw new functions.https.HttpsError("not-found", "Donation data not found");
      }

      // Prevent double-reservation
      if (donation.status !== "active") {
        throw new functions.https.HttpsError(
          "failed-precondition",
          "This item has already been reserved"
        );
      }

      // Prevent donor from reserving their own item
      const donorId = donation.donorId || donation.userId;
      if (donorId === receiverId) {
        throw new functions.https.HttpsError(
          "permission-denied",
          "You cannot reserve your own donation"
        );
      }

      // Deduplicate using idempotency key stored in Firestore
      if (idempotencyKey) {
        const existingKey = await db
          .collection("idempotencyKeys")
          .doc(idempotencyKey)
          .get();

        if (existingKey.exists) {
          const keyData = existingKey.data();
          console.log(`[createPaymentOrder] Duplicate request, returning existing order: ${keyData?.orderId}`);
          return {
            success: true,
            orderId: keyData?.orderId,
            key_id: process.env.RAZORPAY_KEY_ID || "",
          };
        }
      }

      // Create Razorpay order
      const razorpay = new Razorpay({
        key_id: process.env.RAZORPAY_KEY_ID || "",
        key_secret: process.env.RAZORPAY_KEY_SECRET || "",
      });

      const orderAmount = amount || 900; // default ₹9 in paise
      const order = await razorpay.orders.create({
        amount: orderAmount,
        currency: "INR",
        notes: {
          donationId,
          receiverId,
        },
      });

      console.log(`[createPaymentOrder] Razorpay order created: ${order.id}`);

      // Store idempotency key to prevent duplicates
      if (idempotencyKey) {
        await db.collection("idempotencyKeys").doc(idempotencyKey).set({
          orderId: order.id,
          donationId,
          receiverId,
          createdAt: new Date(),
          expiresAt: new Date(Date.now() + 30 * 60 * 1000), // 30 min TTL
        });
      }

      return {
        success: true,
        orderId: order.id,
        key_id: process.env.RAZORPAY_KEY_ID || "",
      };
    } catch (error: any) {
      // Re-throw HttpsErrors as-is
      if (error instanceof functions.https.HttpsError) {
        throw error;
      }
      console.error("[createPaymentOrder] Error:", error);
      throw new functions.https.HttpsError(
        "internal",
        error.message || "Failed to create payment order"
      );
    }
  }
);
