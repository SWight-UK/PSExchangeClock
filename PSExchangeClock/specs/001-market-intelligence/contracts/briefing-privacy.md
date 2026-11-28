# AI Briefing Data and Privacy Contract

This contract applies only if an AI provider is selected and the user explicitly
enables generation. AI briefing is disabled by default and is a later release slice.

## Before Sending

- Show report type, time window, data categories, source freshness, provider/model,
  estimated usage/cost, retention note, and the external-sharing action.
- Obtain explicit consent for the request. Portfolio information is excluded unless
  the user gives separate, specific consent for that report.
- Include only source-approved, sufficiently fresh information and the minimal context
  required. Do not send API keys, credential values, private settings, or transaction
  history by default.
- Enforce the user-configured per-report limit before submitting. Show provider
  billing currency, price basis, estimate, and an enforceable upper bound for all
  billed input, output, and other generation usage, excluding unrelated subscription
  charges. Block generation if that bound is unknown or exceeds the limit; an
  unknown-cost confirmation does not override the limit.

## Request and Response

The request contains a report template identifier, period, normalized evidence records,
source IDs/URLs/timestamps, and output length limit. It does not ask the model to invent
missing values, causes, or forecasts.

The response contains report sections, claim-to-evidence references, provider/model,
usage/cost where available, generation time, and warnings. The application validates
that material factual claims link to supplied evidence, redacts disallowed data, and
labels generated interpretation. Validation failure is shown as a failure, not a
success-shaped report.

## Retention and Failure

- Keep reports only for the user-selected retention period; deletion is explicit and
  does not imply deletion of provider-side abuse-monitoring records.
- Show provider retention terms before consent and recheck them at procurement.
- A provider timeout, quota denial, invalid response, spending limit, or evidence
  validation failure is surfaced with an actionable status; do not silently retry or
  switch provider.
- Charge retries to the same report budget; never reset the limit or incur additional
  unapproved charges. Record estimated and actual usage/cost where available, and
  explicitly mark actual cost unknown when the provider does not report it.
- Do not select a model or enable external requests until the data-processing terms,
  privacy posture, price, and user controls are approved.
