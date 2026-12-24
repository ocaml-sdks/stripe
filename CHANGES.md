## 0.1.0 (unreleased)

First release, with openapi-gen 0.1.0.

- `stripe-api`: the 653 operations of Stripe's API, v1 and v2, in 80
  groups (`Customers`, `Payment_intents`, `Checkout`, `Issuing`,
  `Treasury`, ..., and v2's `V2_core`, `V2_money_management`,
  `V2_billing`, `V2_commerce` and `V2_test_helpers`), with a type and a
  jsont codec for each of their schemas, generated from Stripe's OpenAPI
  specification for its SDKs, at API version `2026-11-18.endive`.
  - Amounts and balances, sizes and the Unix times that the
    specification does not mark are `int64`s; the times it marks are
    `Ptime.t`s; counts and quantities are `int`s.
  - Expandable fields are variants of the ID and the objects it may
    stand for (`Charge_customer.String`, `Customer`, `Deleted_customer`).
  - v2's operations have the names of Stripe's SDKs, with their
    resource (`V2_core.list_accounts`, `close_account`), and v1's
    resources of their own are got and updated (`Balance.get`,
    `Tax.update_settings`).
  - The descriptions' HTML (paragraphs, code, links, emphasis, lists) is
    documentation, with links relative to docs.stripe.com made absolute.
- `stripe-webhooks`: the check of the `Stripe-Signature` header
  (HMAC-SHA256, any `v1` signature, five minutes of tolerance), the 275
  types of v1 events as a polymorphic variant with their objects, and
  v2's 331 thin events: their notification, and the whole event, fetched
  and decoded by type.
- `stripe-api-lwt`, `stripe-api-eio` and `stripe-api-async`: the runners
  of openapi-gen with Stripe's base URL, the `Stripe-Version` header, the
  key from `STRIPE_API_KEY`, an `Idempotency-Key` with each `POST`,
  retries as Stripe's SDKs make them (`Stripe-Should-Retry`, then 409 and
  5xx), and a timeout of 80 seconds for each attempt. File uploads and
  downloads go to `files.stripe.com`, and meter event streams to
  `meter-events.stripe.com`, as the specification says.
- A codec is built when it is first used, so that a program in
  JavaScript or WebAssembly links only the codecs that it uses.
- The runners send their requests with httpc (ocaml-sdks/navette), which
  is openapi-gen's default: a native program needs no backend of its own.
  With Eio, `Openapi_eio.make` takes a switch, which holds the
  connections.
  Plain http only goes to this machine and its local link, unless the
  client is made with `~allow_http:true`, as for a mock server on
  another host.
