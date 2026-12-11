(** Stripe's webhooks: check that a request comes from Stripe, and decode
    the event it carries.

    A webhook endpoint receives each event in the body of a [POST], with a
    [Stripe-Signature] header. Give the body as received, before any
    parsing, with the header and the endpoint's signing secret
    ([whsec_...]):
    {[
      match Stripe_webhooks.event ~secret ~now:(Unix.gettimeofday ()) ~signature body with
      | Ok (_, `Customer_created c) -> Printf.printf "new customer %s\n" c.id
      | Ok (event, _) -> Printf.printf "event %s\n" event.id
      | Error e -> prerr_endline (Stripe_webhooks.error_message Stripe_webhooks.Event.error_message e)
    ]} *)

module Event = Event
module Thin_event = Thin_event

val api_version : string
(** The version of Stripe's API that the events' types are for,
    [2026-11-18.endive]. Stripe renders a v1 event's object at the API
    version of the webhook endpoint, or at the account's default when the
    endpoint has none: create the endpoint with this version
    ([Webhook_endpoints.create]'s [api_version]), so that its events
    decode. *)

val default_tolerance : float
(** 300 seconds, as Stripe's SDKs: a signature older than this is
    refused, so that a request recorded by someone else cannot be
    replayed later. *)

val verify :
  secret:string ->
  ?tolerance:float ->
  now:float ->
  signature:string ->
  string ->
  (unit, string) result
(** [verify ~secret ~now ~signature body] checks the value [signature] of a
    request's [Stripe-Signature] header, [t=TIME,v1=HEX,...], against its
    body [body] and the endpoint's secret: one of its [v1] signatures must
    be the HMAC-SHA256 of [TIME.body], and [TIME] at most [tolerance]
    seconds ({!default_tolerance}) before [now], in seconds since the
    epoch. Use [infinity] not to check the time. The error says why the
    signature is refused. *)

val signature : secret:string -> timestamp:float -> string -> string
(** [signature ~secret ~timestamp body] is the [Stripe-Signature] header
    that Stripe would send with [body] at [timestamp] (seconds since the
    epoch, a whole number), to test an endpoint. *)

(** Why a request is refused. *)
type 'e error =
  | Signature of string  (** Its signature is refused: why. *)
  | Payload of 'e  (** Its body does not decode. *)

val error_message : ('e -> string) -> 'e error -> string
(** [error_message payload_message e] says why the request is refused, in
    one line. *)

val event :
  secret:string ->
  ?tolerance:float ->
  now:float ->
  signature:string ->
  string ->
  (Stripe_api.Event.t * Event.t, Event.error error) result
(** [event ~secret ~now ~signature body] checks the request's signature
    ({!verify}), then decodes the event (API v1) that it carries
    ({!Event.decode}). *)

val notification :
  secret:string ->
  ?tolerance:float ->
  now:float ->
  signature:string ->
  string ->
  (Stripe_api.V2_core_event.t, Thin_event.error error) result
(** [notification ~secret ~now ~signature body] checks the request's
    signature ({!verify}), then decodes the notification of an event of
    API v2 that it carries ({!Thin_event.notification}). Fetch the whole
    event with {!Thin_event.get}. *)
