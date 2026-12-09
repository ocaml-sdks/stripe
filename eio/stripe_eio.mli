(** Send the operations of Stripe's API with Eio.

    This is the runner of [Openapi_eio], made for Stripe's API
    ({!Stripe_api.Api}): its functions return when the answer has
    come, and [Openapi_eio.S] documents them.
    The API's settings come with it: the base URL
    [https://api.stripe.com], the API version that the types are for
    ([Stripe-Version]), an [Idempotency-Key] with each [POST], retries as
    Stripe's own SDKs make them, and a timeout of 80 seconds for each
    attempt. {!Client.from_env} reads a key in [STRIPE_API_KEY] and a base
    URL in [STRIPE_BASE_URL], and [STRIPE_LOG=debug] logs every request on
    stderr.

    [openapi-eio] uses cohttp-eio, with TLS from tls-eio. *)

include Openapi_eio.S
