// PatientWatch — Configurable Constants
//
// All tunable thresholds and API keys are centralized here.
// Adjust these values to calibrate fall detection sensitivity
// and configure external service integrations.

// =============================================================================
// FALL DETECTION THRESHOLDS
// =============================================================================

/// Maximum angle (in degrees) of the torso from vertical before the body
/// is considered "tilted" toward a fall posture.
///
/// How it works: We measure the angle between the shoulder→hip vector and
/// the vertical axis. A standing person has ~0°; a person lying down has ~90°.
/// If the torso angle exceeds this threshold, the "angle condition" is met.
///
/// Lower value = more sensitive (triggers on smaller tilts).
/// Suggested range: 40–60 degrees.
const double kFallAngleThreshold = 45.0;

/// Minimum vertical velocity (in image-space pixels per second) for the
/// hip/shoulder drop to be considered a "rapid fall."
///
/// How it works: We track the Y-coordinate of the midpoint between left and
/// right hips across consecutive frames. If the downward velocity exceeds
/// this threshold within the time window, the "velocity condition" is met.
///
/// Higher value = less sensitive (requires faster drops).
/// Suggested range: 200–500 px/s depending on camera resolution and distance.
const double kFallVelocityThreshold = 300.0;

/// Time window (in milliseconds) over which vertical velocity is measured.
///
/// A shorter window detects very sudden drops; a longer window smooths out
/// noise but may miss quick falls. 1000ms (1 second) is a reasonable default.
const double kFallTimeWindowMs = 1000.0;

/// Cooldown period (in seconds) after a fall is detected.
///
/// During cooldown, no additional fall events will be triggered. This prevents
/// duplicate alerts for the same incident (e.g., the patient is already on the
/// ground and the pose remains horizontal).
const int kFallCooldownSeconds = 30;

// =============================================================================
// WHATSAPP CLOUD API CONFIGURATION
// =============================================================================
// Fill in these values from your Meta Business / WhatsApp Cloud API dashboard.
// See: https://developers.facebook.com/docs/whatsapp/cloud-api/get-started

/// Permanent or temporary access token from Meta Graph API.
const String kWhatsAppAccessToken = 'YOUR_ACCESS_TOKEN';

/// Phone Number ID associated with your WhatsApp Business Account.
const String kWhatsAppPhoneNumberId = 'YOUR_PHONE_NUMBER_ID';

/// Recipient phone number in international format (e.g., '+1234567890').
const String kWhatsAppRecipientNumber = 'YOUR_RECIPIENT_NUMBER';

// =============================================================================
// FIRESTORE CONFIGURATION
// =============================================================================

/// Firestore collection name for fall event logs.
const String kFallEventsCollection = 'fall_events';

/// Placeholder device/patient ID (replace with real identifiers in production).
const String kDefaultDeviceId = 'device_001';
const String kDefaultPatientId = 'patient_001';

// =============================================================================
// UI CONFIGURATION
// =============================================================================

/// Duration (in seconds) the "FALL DETECTED" status banner stays visible.
const int kFallAlertDisplaySeconds = 5;
