(* Stripe's webhooks: the signature check against signatures computed
   apart (Python's hmac), and the decoding of events: a v1 event from
   stripe-mock's fixtures, one built around a customer, and a v2 event and
   its notification from the samples of Stripe's specification. *)

module W = Stripe_webhooks

let read f = In_channel.with_open_bin f In_channel.input_all
let secret = "whsec_test"
let now = 1700000100.
let body = read "plan_created.json"

let verify name ?tolerance ?(secret = secret) ?(now = now) signature body =
  Printf.printf "%s: %s\n" name
    (match W.verify ~secret ?tolerance ~now ~signature body with
    | Ok () -> "ok"
    | Error m -> "refused, " ^ m)

let error = function
  | W.Signature _ -> "signature refused"
  | W.Payload (W.Event.Not_json _) -> "not JSON"
  | W.Payload (W.Event.Invalid _) -> "invalid"

let () =
  print_endline "== Signatures";
  (* Python: hmac.new(b"whsec_test", b"1700000000." + body, sha256). *)
  let expected =
    "aa9cbd880c623e69c9146cbee106f0c6ac821bdcb9098dd901e0503bf0d88c1b"
  in
  let s = W.signature ~secret ~timestamp:1700000000. body in
  Printf.printf "signature as Python's: %b\n" (s = "t=1700000000,v1=" ^ expected);
  Printf.printf "of {}: %b\n"
    (W.signature ~secret ~timestamp:1700000000. "{}"
    = "t=1700000000,v1=35495024f4ef3f94e5a93e22221544c4b75e9a42300cd965ab81cb85cd994e91"
    );
  verify "good" s body;
  verify "upper case, spaces, v0 and two v1"
    ("t=1700000000, v0=00, v1=0000, v1=" ^ String.uppercase_ascii expected)
    body;
  verify "other secret" ~secret:"whsec_other" s body;
  verify "other body" s (body ^ " ");
  verify "too old" ~now:(1700000000. +. 301.) s body;
  verify "old, without tolerance" ~tolerance:infinity ~now:(1700000000. +. 1e6)
    s body;
  verify "no timestamp" ("v1=" ^ expected) body;
  verify "no v1" "t=1700000000,v0=abc" body;
  verify "empty" "" body;
  print_endline "== Events (v1)";
  let show name signature body =
    match W.event ~secret ~now ~signature body with
    | Ok (e, ev) ->
        Printf.printf "%s: %s %s, %s\n" name e.id (W.Event.type_ ev)
          (match ev with
          | `Plan_created p ->
              Printf.sprintf "plan %s, %Ld %s every %s" p.id
                (Option.get p.amount) p.currency
                (Stripe_api.Plan_interval.to_string p.interval)
          | `Customer_created c ->
              Printf.sprintf "customer %s, balance %Ld" c.id
                (Option.value c.balance ~default:0L)
          | `Other (t, _) -> "other: " ^ t
          | _ -> "?")
    | Error e -> Printf.printf "%s: %s\n" name (error e)
  in
  let signed body = (W.signature ~secret ~timestamp:1700000000. body, body) in
  let event typ obj =
    Printf.sprintf
      {|{"id":"evt_1","object":"event","api_version":"2026-11-18.endive","created":1700000000,"livemode":false,"pending_webhooks":1,"request":{"id":null,"idempotency_key":null},"type":%S,"data":{"object":%s}}|}
      typ obj
  in
  let s, b = signed body in
  show "plan.created (stripe-mock)" s b;
  let s, b = signed (event "customer.created" (read "customer.json")) in
  show "customer.created" s b;
  let s, b = signed (event "customer.created" {|{"id":1}|}) in
  show "customer.created, not a customer" s b;
  (* Rendered at another API version, the event says so. *)
  (match
     W.Event.decode
       (Printf.sprintf
          {|{"id":"evt_2","object":"event","api_version":"2020-08-27","type":"customer.created","data":{"object":{"id":1}}}|})
   with
  | Error (W.Event.Invalid { message; _ }) ->
      Printf.printf "another version: invalid, the message names it: %b\n"
        (String.ends_with
           ~suffix:
             "(the event is of API version 2020-08-27, and these types are for \
              2026-11-18.endive)"
           message)
  | _ -> print_endline "another version: decoded?!");
  let s, b = signed (event "something.new" {|{"id":"x"}|}) in
  show "unknown type" s b;
  let s, b = signed "{" in
  show "not JSON" s b;
  show "unsigned" "t=1700000000,v1=00" body;
  print_endline "== Events (v2)";
  let note = read "v2_notification.json" in
  (match
     W.notification ~secret ~now
       ~signature:(W.signature ~secret ~timestamp:1700000000. note)
       note
   with
  | Ok n -> (
      Printf.printf "notification: %s, %s\n" n.id
        Stripe_api.V2_core_event.(n.type_);
      match n.related_object with
      | Some r ->
          Printf.printf "  about: %s %s, %s\n" r.type_
            (Option.value r.id ~default:"(no id)")
            r.url
      | None -> print_endline "  about: nothing?!")
  | Error _ -> print_endline "notification: refused");
  match W.Thin_event.decode (read "v2_account_closed.json") with
  | Ok (`V2_core_account_closed e as ev) ->
      Printf.printf "event: %s %s\n" e.id (W.Thin_event.type_ ev)
  | Ok ev -> Printf.printf "event: %s?\n" (W.Thin_event.type_ ev)
  | Error (W.Thin_event.Invalid { message; _ }) ->
      Printf.printf "event: invalid, %s\n" message
  | Error (W.Thin_event.Not_json _) -> print_endline "event: not JSON"
