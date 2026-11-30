# Agent instructions

## Local workspace

- The Atlanta Hawks Go services are separate Git repos under `~/code`. Start in the repo that owns the behavior and follow its nearest comparable code and tests.
- Look in `~/code/svclib` for shared Go service helpers, `~/code/bbauth` for authentication, and `~/code/bbdocs` for release-pinned API and storage reference docs. Deployment charts and Argo CD apps are in `~/code/analytics-k8s`. Terraform is in `~/code/analytics-infra`.
- Shared agent instructions live in `~/dotfiles/agents/AGENTS.md`. `~/AGENTS.md` and `~/.codex/AGENTS.md` resolve there, and `~/.claude/CLAUDE.md` imports `~/AGENTS.md`. Edit shared skills in `~/dotfiles/agents/.agents/skills`, which is reachable through `~/.agents/skills` and the corresponding Claude skill links.

## Git

- Don't add a `Co-Authored-By` trailer or any other AI attribution line to commit messages.

## Code style

- Omit trailing punctuation in prose code comments

## Markdown

- Keep Markdown easy to read as plain text. Use lists or short sections in place of tables.

## Go style

- Prefer explicit, straightforward code. Keep the main path readable from top to bottom with early returns for invalid input and errors. Use keyed literals to keep meaningful field names and values together.
- Keep related code and tests together by resource or operation. Reuse existing helpers for shared behavior and keep short, independent logic close to where it is used. Extract a helper or interface when it expresses a useful boundary or removes meaningful duplication.
- Keep HTTP handlers focused on reading and validating inputs, calling the configured dependency, and writing the response. Pass `r.Context()` through to downstream calls. Keep persistence, vendor access, and job orchestration in their own packages.
- Add operation context when wrapping dependency errors. Follow the nearby `svclib.Err` and `svclib.Errc` conventions for structured API errors and use `%w` for ordinary Go error wrapping. Use `svclib.RespondWith` and `svclib.RespondWithError` at the HTTP boundary.
- Format Go code and follow the repo's lint configuration. The service repos group imports with `goimports -local=github.com/atlanta-hawks`.

## Go API servers

- Declare the HTTP method, path, handler, and auth requirements together in the feature's
  `api/endpoints.go`. Mount new endpoint groups through `internal/server/service` so they run
  through the shared middleware. Follow nearby `RequireAuth` and `RequireAction` usage.
- Construct stores and clients in service setup and pass them into the services that use them.
  Expose the handler's dependencies through `reqres.ServerContext` and `Service.Context()`.
- Keep public request and response types and shared query parameter names in
  `pkg/<service>types`. Reuse `svclib.Query()` in Go clients and `mdblib.QueryFilter` in handlers
  where they fit the endpoint's filter semantics.
- Validate inputs and apply defaults on the server. Preserve the endpoint's behavior for omitted
  and repeated parameters, explicit zero or false values, and pagination. Check how the client
  encodes those inputs. For example, `BoolOpt` omits `false`.
- Use explicit conversions where vendor payloads, stored models, and public JSON differ. Treat
  field names, identifier formats, and empty response shapes such as `[]` versus `null` as part
  of the API contract.
- When changing an endpoint used by the Go client, check that the handler, typed client method,
  `Client` interface, and `pkg/<service>inject` test double agree. Check downstream call sites
  when changing an exported signature or wire behavior.
- Make ingestion safe to retry. Use stable record keys for upserts and a transaction when a
  multi-step replacement must succeed or fail as a unit.

## Go tests

Follow the nearest comparable tests in the repo. For shared patterns, look at bbops,
second-spectrum, catapult, and realgm. Put each case at the layer that owns the behavior.
For example, an API test can check how repeated query parameters become a filter, a domain
test can verify that filter against stored records, and a client test can exercise the typed
filter through the running service.

### Test construction

- Name subtests after expected behavior, such as `should fail with an invalid date param`.
  Use separate subtests when the setup or assertions differ. For cases with the same setup
  and assertions, declare an anonymous struct slice directly in
  `for _, tc := range []struct { ... }`. Use keyed literals with `description` first, followed
  by the inputs and expected fields that vary. Call `t.Run` with the description and a
  behavior prefix where helpful.
- Inline full paths and inputs in request literals, response literals in mock returns, and
  expected values in assertions. Repeat small literals where they are used. Inside a case
  loop, keep common values directly in the request or assertion. Give the mock and the
  assertion independent literals so each shows which value the test expects at that boundary.
- Use clear fixture values at every layer, including HTTP fixtures. Prefer
  `Alias: "mock_alias"` for strings and use distinct numbers starting at `1`. Use April 12,
  1958 as the default date, `19580412` for compact dates, and
  `time.Date(1958, 4, 12, 1, 1, 1, 1, time.UTC)` for a date-time with nonzero components.
  Choose values that satisfy the format or behavior the case exercises.
- Use `svclib/testing/assert` and compare typed results. For a structured service error, use
  `errors.As` to inspect the `svclib.Error` code and data alongside the message. Keep mocks
  and mutable fixtures scoped to the subtest that uses them, and restore swapped dependencies
  or clocks with `defer` or `t.Cleanup`. Keep subtests serial when they share mutable state.

### Tests by layer

#### Proxy and vendor adapters

- Test an upstream HTTP client against `httptest.NewServer` or the repo's vendor server
  fixture. Point the real client at the fake and check the relevant method, path, query,
  headers, and body. Return literal vendor payloads or error statuses, then assert the
  decoded output or translated error. See `teamworks/internal/proxy/client_events_test.go`.
- For proxy service logic, call the service directly with an injected vendor client or
  `storagelib.MockClient`. Assert the meaningful arguments, such as a vendor ID or storage
  path, and the resulting data or wrapped error. Test parsers directly with representative
  input and malformed data. See `catapult/internal/proxy/service_teams_test.go` and
  `second-spectrum/internal/proxy/service_teams_test.go`.

#### Domain models and stores

- Test stored-to-public conversions with minimal and populated values. Include identifiers,
  date formats, and optional fields when the conversion handles them. Follow nearby BSON
  tests for stored types. See `realgm/internal/domain/team_test.go`.
- Call the domain service directly. Use `mdblib.MockCollection` to force store failures or
  return documents that fail decoding. Use a real test store when the behavior depends on
  MongoDB, such as query matches, ordering, upserts, or transactions. Seed the records the
  case needs and read back writes to verify persisted values and affected records.
  See `catapult/internal/domain/service_teams_test.go`.

#### ETL, workflows, and scheduler

- Test transformations directly with typed inputs and outputs. For jobs, inject the upstream
  and write dependencies and run the handler with `DoWork`. When the job reports progress,
  buffer `joblib.JobDoc.Updates` for all expected sends or drain it concurrently. Check the
  writes, relevant progress or result updates, and errors. See
  `catapult/internal/etl/extract_teams_test.go` and `smart/internal/etl/injuries_refresh_test.go`.
- For a workflow that calls another service, use its `pkg/*inject` client and assert the
  requests, state transitions, and failure handling the workflow owns. See
  `bbops/internal/conductor/workflows/second_spectrum_files_refresh_test.go`.
- For ETL kickoff and scheduler routes, check job creation or lookup through the API. Assert
  the job name, initial status, or typed job data as appropriate. Exercise the worker directly
  for transformation and write behavior. See `catapult/internal/etl/api/extract_teams_test.go`
  and `catapult/internal/scheduler/api/extract_teams_test.go`.

#### HTTP API

- In `internal/*/api`, start the local service with the repo's harness and send requests
  with `th.Do(harness.Request{...})`. For authenticated endpoints, test unauthenticated
  access first. Then use `th.Login()` and `UseAuth: true` for invalid input, dependency
  errors, and success as applicable. Where the route requires an action, cover both denied
  and permitted users with the harness's test identities.
- Inject and restore dependencies inside each subtest that needs them. Assert the filter,
  request, or options passed to a dependency when that translation is part of the behavior.
  Cover defaults and meaningful query or body variants using literal inputs.
- Defer closing the response body. Assert the HTTP status and decode the body into the public
  response type with `svclib.DecodeInto`. For errors, decode `svclib.ErrResponse` and check its
  status, code, message, relevant data, and nonempty request reference (`Xref`).
  See `catapult/internal/domain/api/teams_test.go`.

#### Public types and Go clients

- In `pkg/*types`, test JSON with minimal and fully populated objects. Compare against
  explicit JSON or use `assert.Snapshot` where the repo uses snapshots. Check omitted fields,
  explicit zero values, and `null` or empty collections when they matter. Test unmarshaling
  from known JSON for types with meaningful input behavior. For intentional contract changes,
  use `UPDATE_SNAPSHOTS=true` on the focused test and review the diff.
  See `catapult/pkg/catapulttypes/domain_team_test.go` and
  `realgm/pkg/realgmtypes/domain_team_test.go`.
- In `pkg/*client`, default to calling the local service through its harness with mocked
  dependencies. Build the real client against `th.ServiceURL()`, use the harness token for
  authenticated calls, and assert typed results or `svclib.ResponseError` fields. When using
  a standalone HTTP mock, define it in the client test and verify the outgoing request and
  the response or error decoding. See `catapult/pkg/catapultclient/domain_teams_test.go`.

#### Server configuration

- Test configuration decoding and validation directly against explicit inputs. Check the
  defaults applied to omitted settings and errors for invalid values. See
  `smart/internal/server/config_test.go`.

### Test resources and focused runs

- Follow the package's `TestMain` and `use_shared_resources_test.go` for setup. Use the repo's
  `internal/core/testing` resource helpers for Docker-backed stores and local fixtures.
  Select a MongoDB replica set for tests that exercise real transactions. Close harnesses and
  test servers when the case finishes.
- Start with the affected package and test. For example, from the Catapult repo run
  `make test TESTDIR=./internal/domain/api TESTRUN=TestTeamsGet`. Check the repo's Makefile
  before running a broader suite.
