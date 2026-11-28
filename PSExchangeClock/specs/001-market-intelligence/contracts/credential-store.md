# Credential Store Contract

This internal boundary stores provider credentials for the current Windows user. It
does not add a public PowerShell command or expose a vault implementation to provider
adapters.

## Responsibilities

- Provide `Get`, `Set`, and `Remove` operations keyed by an opaque credential
  reference associated with a provider and purpose.
- Use Windows Credential Manager generic credentials by default, preserving the
  existing `CountdownDashboard_<service>` target names. Reject credentials that
  exceed the platform blob limit rather than truncating them.
- Preserve the optional SecretManagement backend for users with a registered vault,
  and preserve the Windows-only CLIXML backend's existing `SecureString` map format.
  Backend choice remains explicit and must not silently change when a backend fails.
- Keep secrets out of application preferences, source catalogs, cache, portfolio
  storage, diagnostics, exception text, persisted URLs, fixtures, and default exports.
- Return a clear non-secret status for missing, inaccessible, or unreadable
  credentials so the UI can request user action without repeatedly retrying.

## Secret Lifecycle

Provider setup accepts a secret through a masked control and saves it directly to the
selected backend. The UI must not display a stored value; show only whether a
credential is configured. Replacing or removing a credential requires an explicit
user action. Provider adapters obtain a secret only when constructing an
authenticated request, keep it in a secure representation where practical, and
minimize its in-memory lifetime. Prefer authentication headers. If an API requires a
query parameter, keep the secret-bearing URI transient and redact it from all
diagnostics and errors.

The CLIXML backend stores the existing map of `SecureString` values at the established
per-user location; it must not be expanded to serialize general settings. Windows
DPAPI protection is bound to the user and machine, so the file is not a portable
credential backup. Guard it by platform and report unsupported use rather than
writing plaintext. A corrupt file is not silently removed; offer replacement or
removal.

When migrating legacy plaintext preference values, securely save and read back each
credential before removing the old preference field. Do not place a migrated value in
a visible text control. If secure storage fails, preserve recoverability, surface a
safe actionable error, and do not silently erase the only copy.

## Failure Semantics

- Missing credentials produce a visible configuration-required state; they are not
  interpreted as a successful anonymous request unless the provider explicitly
  supports anonymous access.
- Vault access errors and authentication failures are surfaced as sanitized
  user-visible status, without secret-bearing exception details.
- Failed or corrupt reads do not trigger automatic deletion, backend switching, or
  repeated authentication retries.
- If neither selected backend can safely store the credential, do not enable that
  credential-dependent provider.

## Validation Expectations

Use fake providers and fake secrets for general tests. Windows-only tests use a unique
Credential Manager target and always remove it during teardown. Verify
save/read/replace/delete, blob-size validation, selected-backend failure, CLIXML
round-trip and corruption, legacy preference migration, missing-entry recovery, and
redaction. Test SecretManagement with a throwaway registered vault. No routine test
uses live provider credentials.
