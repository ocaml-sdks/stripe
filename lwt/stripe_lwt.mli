(** Send the operations of Stripe's API with Lwt.

    This is the runner of [Openapi_lwt], made for Stripe's API
    ({!Stripe_api.Api}): its functions return Lwt promises, and [Openapi_lwt.S] documents them.
    The API's settings come with it: the base URL
    [https://api.stripe.com], the API version that the types are for
    ([Stripe-Version]), an [Idempotency-Key] with each [POST], retries as
    Stripe's own SDKs make them, and a timeout of 80 seconds for each
    attempt. {!Client.from_env} reads a key in [STRIPE_API_KEY] and a base
    URL in [STRIPE_BASE_URL], and [STRIPE_LOG=debug] logs every request on
    stderr.

    Natively, the requests go through httpc, openapi-lwt's default
    backend; a program may link another one instead, such as
    [openapi-lwt-curl]. Compiled with js_of_ocaml or wasm_of_ocaml, it
    links [openapi-lwt-js], which uses [fetch]. *)

include Openapi_lwt.S
