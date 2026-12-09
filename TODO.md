# To do

The work planned on the Stripe SDK. A finished item is deleted from this
list: [CHANGES.md](CHANGES.md) says what was done. The work on the
generator and the runners is in
[openapi-gen's list](https://github.com/ocaml-sdks/openapi-gen/blob/main/TODO.md).

## Release

- **Release 0.1.0**, with openapi-gen.

## Bindings

- **Live checks that change things**: the checks run against Stripe's
  API only read (`checks/live/read_check.exe`). Creating a customer, a
  payment with a test card, a refund and a file, in test mode, would
  check the requests that stripe-mock accepts against the real API.
- **Backward pages**: v1's lists also page backward (`ending_before`,
  the first item's ID) and v2's give `previous_page_url`; the runners
  follow pages forward only.
- **Thin events of v1 resources**: some of v2's event types are about
  v1 objects (`v1.billing.meter.error_report_triggered`); their related
  object could be fetched with the v1 operation of its type.
- **The webhooks' events from openapi-gen**: once openapi-gen has an
  emitter of variants chosen by a string, `gen/src/events.ml` can use
  it.
