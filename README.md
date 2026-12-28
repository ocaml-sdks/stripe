# OCaml bindings for Stripe's API

This repository lets you use [Stripe's API](https://docs.stripe.com/api)
from OCaml:

- **Every operation**, in modules such as
  `Stripe_api.Customers`, `Stripe_api.Payment_intents` and
  `Stripe_api.Checkout`, with the newer v2 API in `Stripe_api.V2_core`
  and its siblings. They are generated from Stripe's OpenAPI
  specification, with its documentation.
- **Webhooks**: the check of Stripe's signature, and a type for each of
  its hundreds of kinds of event.

One client sends the requests, with Lwt, Eio or Async, natively or, with
Lwt, in JavaScript and WebAssembly. It retries failed requests as
Stripe's own SDKs do, with an idempotency key so that a payment is never
made twice.

The generator, the runtime and the runners are a separate project,
[openapi-gen](https://github.com/ocaml-sdks/openapi-gen).

## Getting started

The packages are not released yet. Pin them from this repository, from
openapi-gen, and from navette, whose httpc sends the requests:

<!-- $MDX skip -->
```sh
for p in navette-kit navette-wire navette-httpc navette-httpd navette-lwt navette-eio navette-async; do
  opam pin add -n $p.0.1 git+https://github.com/ocaml-sdks/navette.git
done
opam pin add -n git+https://github.com/ocaml-sdks/openapi-gen.git
opam pin add -n git+https://github.com/ocaml-sdks/stripe.git
opam install stripe-api-lwt
```

### A first customer

This program creates a customer in your account and prints its ID. Its
`dune` file:

<!-- $MDX skip -->
```dune
(executable
 (name main)
 (libraries stripe-api stripe-api-lwt lwt.unix))
```

and `main.ml`:

```ocaml
module S = Stripe_api

let () =
  let client = Stripe_lwt.Client.from_env () in
  let op =
    S.Customers.create ~body:(S.Customers.Create_body.make ~email:"jenny@example.com" ~name:"Jenny Rosen" ()) ()
  in
  let c = Lwt_main.run (Stripe_lwt.run client op) in
  print_endline c.id
```

`S.Customers.create` describes the request, and `Stripe_lwt.run` sends
it and decodes the answer, an `S.Customer.t`. The body is a record with
a `make` function whose arguments are the API's parameters: the optional
ones are optional arguments.

`Client.from_env` reads your secret key in `STRIPE_API_KEY`. Use a test
key, `sk_test_...`, while you try things: test mode never moves money.
Set `STRIPE_LOG=debug` to see each request on stderr, without the key.
`STRIPE_LOG=trace` also prints the bodies of requests and responses, the
first 4 KB of each. They hold whatever the API exchanges, such as a
payment's client secret, so use `trace` to debug, not in logs that
others read.

Every request names the version of the API that the types were
generated for, `2026-11-18.endive`, in the `Stripe-Version` header, so
that the answers have the shape the types expect, whatever the default
version of your account.

### Amounts are in cents

Amounts are `int64`s, in the currency's smallest unit: 1000 is $10.00,
and 1000 is ¥1000, since yen have no smaller unit. This payment intent
asks for $20.00:

```ocaml
let pay client customer =
  S.Payment_intents.create
    ~body:(S.Payment_intents.Create_body.make ~amount:2000L ~currency:"usd" ~customer ())
    ()
  |> Stripe_lwt.run client
```

Unix times are `Ptime.t`s where the specification marks them, as for a
customer's `created`, and `int64`s where it does not. Other integers,
such as counts and quantities, are plain `int`s.

### Lists

The operations that list things, such as `S.Customers.list`, return a
page at a time, of up to 100 items. `Stripe_lwt.all` follows the pages
and returns every item, and `Stripe_lwt.items` gives them as a lazy
sequence, which fetches a page when it needs it:

```ocaml
let emails client =
  Lwt.map
    (List.filter_map (fun (c : S.Customer.t) -> c.email))
    (Stripe_lwt.all client (S.Customers.list ~limit:100 ()))
```

The search operations, such as `S.Customers.search`, take a query in
[Stripe's search language](https://docs.stripe.com/search) and return
pages too.

### Expanded objects

Many fields hold either an object's ID or the object itself, which
Stripe includes when you ask for it with `~expand`. A charge's
`customer` is one of them, a variant of the two:

```ocaml
let charge_email client id =
  Lwt.map
    (fun (ch : S.Charge.t) ->
      match ch.customer with
      | Some (S.Charge_customer.Customer c) -> c.email
      | Some (String id) -> Some ("not expanded: " ^ id)
      | Some (Deleted_customer _ | Other _) | None -> None)
    (Stripe_lwt.run client (S.Charges.get ~charge:id ~expand:[ "customer" ] ()))
```

### Errors, retries and idempotency

A failure raises `Stripe_lwt.Error`. For an error that Stripe answered,
its argument is `Status`, with the error's type, such as
`card_error`, its code, such as `card_declined`, the parameter at fault,
and its message. `Openapi_runner.pp_error` prints any error:

```ocaml
let refund client charge =
  Lwt.catch
    (fun () -> Lwt.map (fun (r : S.Refund.t) -> "refunded: " ^ r.id) (Stripe_lwt.run client (S.Refunds.create ~body:(S.Refunds.Create_body.make ~charge ()) ())))
    (function
      | Stripe_lwt.Error (Openapi_runner.Status { code = Some "charge_already_refunded"; _ }) ->
          Lwt.return "already refunded"
      | Stripe_lwt.Error e -> Lwt.return (Format.asprintf "%a" Openapi_runner.pp_error e)
      | e -> Lwt.fail e)
```

Each `POST` carries an `Idempotency-Key` header, the same for all the
attempts of one call. If a network error hides whether Stripe made the
payment, the retry cannot make it twice: Stripe answers with the first
attempt's result. Requests are retried as Stripe's SDKs retry them:
when Stripe says to in its `Stripe-Should-Retry` header, and otherwise
after a network error, a 409 or a 5xx. Rate limits, 429s, are retried
too. Each attempt may take 80 seconds; `Client.make ~timeout` changes
that, and `Client.with_ ~timeout` gives a copy of a client another
timeout for some calls.

### Connected accounts

With Stripe Connect, a platform acts on behalf of the accounts it
manages by naming one in the `Stripe-Account` header. `Client.with_`
gives a copy of a client that sends it, with the client's credentials
and other settings:

```ocaml
let connected_balance client account =
  Stripe_lwt.run (Stripe_lwt.Client.with_ ~headers:[ ("Stripe-Account", account) ] client) (S.Balance.get ())
```

### Webhooks

Stripe sends events, such as a payment that succeeded, to your
endpoint in the body of a `POST`, signed in the `Stripe-Signature`
header with your endpoint's secret, `whsec_...`. `stripe-webhooks`
checks the signature against the body as you received it, before any
parsing, then decodes the event:

```ocaml
let handle ~secret ~signature body =
  match Stripe_webhooks.event ~secret ~now:(Unix.gettimeofday ()) ~signature body with
  | Ok (_, `Payment_intent_succeeded pi) -> Printf.printf "paid: %s, %Ld %s\n" pi.id pi.amount pi.currency
  | Ok (e, _) -> Printf.printf "%s: ignored\n" e.id
  | Error e -> prerr_endline (Stripe_webhooks.error_message Stripe_webhooks.Event.error_message e)
```

Each kind of event is a case of `Stripe_webhooks.Event.t`, with the
object it is about. A signature older than five minutes is refused, so
that someone who recorded a request cannot replay it later.

Stripe writes an event's object in the shape of the API version of the
endpoint, or of your account's default version if the endpoint has
none. The types are those of `Stripe_webhooks.api_version`,
`2026-11-18.endive`: give that version when you create the endpoint, in
the Dashboard or with `S.Webhook_endpoints.create`'s `api_version`, so
that its events decode. An event of another version that does not
decode is an error whose message names both versions.

The events of the v2 API are "thin": the request carries only the
event's ID, type and the object it is about. `Stripe_webhooks.notification`
checks and decodes it, and `Stripe_webhooks.Thin_event.get` fetches the
whole event, as a case of `Stripe_webhooks.Thin_event.t`.

### The v2 API

Stripe's newer operations, such as those of `S.V2_core` for accounts and
events, have the names that Stripe's own SDKs give them, and send JSON
bodies. Their lists are pages too:

```ocaml
let accounts client =
  Lwt.map
    (List.map (fun (a : S.V2_core_account.t) -> a.id))
    (Stripe_lwt.all client (S.V2_core.list_accounts ~limit:20 ()))
```

### With Eio or Async

`stripe-api-eio` and `stripe-api-async` have the same functions, in
`Stripe_eio` and `Stripe_async`. With Eio, a client needs a switch,
which holds its connections, the network and a clock:

```ocaml
let eio_balance () =
  Eio_main.run @@ fun env ->
  Eio.Switch.run @@ fun sw ->
  let conn = Openapi_eio.make ~sw ~net:(Eio.Stdenv.net env) ~clock:(Eio.Stdenv.clock env) () in
  let client = Stripe_eio.Client.from_env conn in
  let b = Stripe_eio.run client (S.Balance.get ()) in
  List.iter (fun (a : S.Balance_amount_available.t) -> Printf.printf "%Ld %s\n" a.amount a.currency) b.available
```

## The packages

| Package | What it has |
|---|---|
| `stripe-api` | The operations and their types, with no I/O |
| `stripe-webhooks` | The check of webhooks' signatures, and their events |
| `stripe-api-lwt` | The runner for Lwt. Natively, it sends the requests with httpc; link `openapi-lwt-js` in JavaScript |
| `stripe-api-eio` | The runner for Eio (OCaml 5.1 or later) |
| `stripe-api-async` | The runner for Async (OCaml 5.1 or later) |

## Working on the bindings

`api/` and the events of `webhooks/` are generated, and committed so
that building the packages needs neither the specification nor the
generator:

- `gen/gen-api.sh` regenerates them from `gen/spec/stripe.json`, with
  the front end in `gen/src/`, which holds what the specification does
  not say: the key's variable, the version header, the retries, which
  integers are `int64`s, the names of v2's operations, and the events.
- `gen/update-spec.sh` fetches the latest specification from
  [stripe/openapi](https://github.com/stripe/openapi), regenerates the
  bindings and lists what changed. A weekly workflow runs it and opens a
  pull request when something changed.

Development uses a checkout of openapi-gen, linked as `openapi-gen`:

<!-- $MDX skip -->
```sh
git clone https://github.com/ocaml-sdks/openapi-gen.git ../openapi-gen
ln -s ../openapi-gen openapi-gen
dune build
dune test
```

`dune test` checks, without the network, what requests the operations
send and how webhooks are checked and decoded. The other checks:

- `checks/mock/run.sh` runs requests against
  [stripe-mock](https://github.com/stripe/stripe-mock), Stripe's mock
  server, which must be installed: every list that needs no argument,
  and requests with nested bodies and a file. It needs no key.
- `checks/live/read_check.exe` asks Stripe's API, with a test key in
  `STRIPE_API_KEY`, for the balance, a few pages of customers and of
  events, and an unknown customer. It changes nothing.

## License

ISC, for the code of this repository. Stripe's specification, in
`gen/spec/`, is Copyright Stripe, under the MIT License; see
[gen/spec/README.md](gen/spec/README.md).
