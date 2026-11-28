# Security policy

PSExchangeClock is a hobby project maintained by one person. Only the latest
release on the PowerShell Gallery receives fixes.

## Reporting a vulnerability

Please don't open a public issue. Use GitHub's private reporting instead:
**Security → Report a vulnerability** on
https://github.com/SWight-UK/PSExchangeClock/security/advisories/new

Include the affected version, steps to reproduce, and the impact you expect.
I'll aim to reply within two weeks. This is best effort, not a guaranteed
response time.

## Scope

Useful reports include:

- API keys exposed by the module (for example in logs, preferences, or caches)
- unsafe handling of data from feeds or providers
- issues in the release workflow that could allow a tampered package to be published

The accuracy of third-party market data is out of scope.
