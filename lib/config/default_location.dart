// Central place for default coordinates used across the app.
// These are last-resort fallbacks only used when GPS and user profile both fail.
// The app should always prefer detected GPS location or user profile data.

const double kDefaultLat = 17.385044;
const double kDefaultLng = 78.486671;
const String kDefaultAddress = "Detecting location...";
