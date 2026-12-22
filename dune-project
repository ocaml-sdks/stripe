(lang dune 3.18)
(name stripe-api)
(generate_opam_files true)
(license ISC)
(authors "Jérôme Vouillon")
(maintainers "Jérôme Vouillon <jerome.vouillon@gmail.com>")
(source (github ocaml-sdks/stripe))
(documentation https://ocaml-sdks.github.io/stripe/)
(maintenance_intent "(latest)")

(package
 (name stripe-api)
 (synopsis "Bindings for the whole of Stripe's API, generated from Stripe's OpenAPI specification")
 (description "All of Stripe's API's operations, v1 and v2, one module per group (Stripe_api.Customers, Stripe_api.Payment_intents, Stripe_api.Checkout, ..., Stripe_api.V2_core), with a type and a jsont codec for each schema. An operation describes a request and decodes its response, without I/O: run it with stripe-api-lwt, stripe-api-eio or stripe-api-async.")
 (tags (stripe payments openapi))
 (depends (ocaml (>= 4.14)) dune (openapi-runtime (>= 0.1.0)) (jsont (>= 0.4.0)) (bytesrw (>= 0.1.0)) (ptime (>= 1.2.0))))

(package
 (name stripe-webhooks)
 (synopsis "Check and decode the webhooks of Stripe's API")
 (description "The check of the Stripe-Signature header of Stripe's webhooks (HMAC-SHA256, with a tolerance on the time), and the decoders of their events: v1's, one case per type of event with its object, and v2's thin events, their notification and the whole event, one case per type.")
 (tags (stripe webhooks))
 (depends (ocaml (>= 4.14)) dune (stripe-api (= :version)) (openapi-runtime (>= 0.1.0)) (jsont (>= 0.4.0))))

(package
 (name stripe-api-lwt)
 (synopsis "Run the operations of Stripe's API with Lwt, natively and in JavaScript")
 (description "openapi-lwt with Stripe's base URL, API version, key, idempotency keys, retry rules and timeout. openapi-lwt is a dune virtual library: link one of openapi-lwt-curl, openapi-lwt-cohttp (native) or openapi-lwt-js (js_of_ocaml / wasm_of_ocaml).")
 (tags (stripe lwt))
 (depends (ocaml (>= 4.14)) dune (stripe-api (= :version)) (openapi-runtime (>= 0.1.0)) (openapi-lwt (>= 0.1.0)) (lwt (>= 5.7.0))))

(package
 (name stripe-api-eio)
 (synopsis "Run the operations of Stripe's API with Eio")
 (description "openapi-eio (cohttp-eio, with TLS from tls-eio) with Stripe's base URL, API version, key, idempotency keys, retry rules and timeout.")
 (tags (stripe eio))
 (depends (ocaml (>= 5.1)) dune (stripe-api (= :version)) (openapi-runtime (>= 0.1.0)) (openapi-eio (>= 0.1.0)) (eio (>= 1.0))))

(package
 (name stripe-api-async)
 (synopsis "Run the operations of Stripe's API with Async")
 (description "openapi-async with Stripe's base URL, API version, key, idempotency keys, retry rules and timeout. A program links openapi-async's backend too: openapi-async-curl, with libcurl.")
 (tags (stripe async))
 (depends (ocaml (>= 5.1)) dune (stripe-api (= :version)) (openapi-runtime (>= 0.1.0)) (openapi-async (>= 0.1.0)) (async_kernel (>= v0.16))))
