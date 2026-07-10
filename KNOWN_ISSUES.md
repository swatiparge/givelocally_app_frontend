# Known Issues — v1.0.0+20

1. **GPS/address** — GPS not working; address detail too limited.
2. **Reserve/verify/pickup auth fails** (either side); pickup code gave "Donation ID not found" (fixed, needs re-test). Blocks Karma & Reserved→Completed testing.
3. **No unique donation ID/reference number** — only internal Firestore ID exists.
4. **Stats/category bugs** — "Received" stat showed zero (fixed, needs re-test); Appliances "Other" throws "Invalid category" (not yet checked).
5. **Stationery categories too narrow** — only Class 8–12; need Fiction/Non-Fiction/Novels + College section.
6. **Missing features** — can't delete a posted request; Dispute Centre not working (needs support email/chat); Privacy not enforced (donee sees donor details despite visibility setting).
7. **UI polish** — field needs 20 chars but labeled "Optional"; category logos missing on home; "Need Something" ribbon at bottom, should be near top.

*Events Module: pending spec.*
