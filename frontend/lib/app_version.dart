/// Application version displayed in the UI for support and troubleshooting.
///
/// Must stay in sync with the version in `frontend/pubspec.yaml` (without the
/// optional `+<build>` suffix). Enforced by automated tests.
const String appVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.5.0',
);
