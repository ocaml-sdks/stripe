(* What operations send: URLs and their queries, form bodies (nested
   objects, lists, metadata, large amounts), multipart uploads, hosts other
   than api.stripe.com, v2's JSON bodies, the API version, and the
   Idempotency-Key that each POST gets, the same for all its attempts. *)
module S = Stripe_api

(* A map from a list (String_map.of_list needs OCaml 5.1). *)
let map l =
  List.fold_left
    (fun m (k, v) -> Openapi_runtime.String_map.add k v m)
    Openapi_runtime.String_map.empty l

module R = Openapi_runner

let auth = R.with_headers S.Api.headers (R.Token "sk_test_123")

(* The operation's host, else the API's, as the runners choose. *)
let base_url op =
  Option.get (Openapi_runtime.request_base_url ~default:S.Api.base_url op)

let show ?(body = true) name op =
  let r = R.to_http ~base_url:(base_url op) ~user_agent:"test" ~auth op in
  let r, idempotent = R.Retry.prepare ~rules:S.Api.retry_rules op r in
  Printf.printf "== %s\n%s %s\n" name r.meth r.url;
  List.iter
    (fun (k, v) ->
      match String.lowercase_ascii k with
      | "authorization" ->
          Printf.printf "  %s: %s\n" k
            (if v = "Bearer sk_test_123" then "Bearer (the key)" else "?!")
      | "idempotency-key" ->
          Printf.printf "  %s: (%d characters)\n" k (String.length v)
      | "content-type" when String.starts_with ~prefix:"multipart/form-data" v
        ->
          Printf.printf "  %s: multipart/form-data\n" k
      | "user-agent" ->
          (* The runtime's and OCaml's versions vary: their place only. *)
          Printf.printf "  %s: %s\n" k
            (if String.starts_with ~prefix:"test ocaml-openapi/" v then
               "test ocaml-openapi/(version) (OCaml (version))"
             else v)
      | _ -> Printf.printf "  %s: %s\n" k v)
    (List.sort compare r.headers);
  Printf.printf "  idempotent: %b\n" idempotent;
  match r.body with
  | Some b when body -> Printf.printf "  body: %s\n" b
  | Some b ->
      (* The parts' headers: their names, and the file's type. *)
      List.iter
        (fun l ->
          let l = String.trim l in
          if String.starts_with ~prefix:"Content-" l then
            Printf.printf "  part: %s\n" l)
        (String.split_on_char '\n' b)
  | None -> ()

let () =
  show "list, with a range and expand"
    (S.Customers.list ~limit:3 ~expand:[ "data.default_source" ]
       ~created:
         (S.Customers.List_created.Range_query_specs
            (S.Customers.List_created_range_query_specs.make ~gte:1700000000L ()))
       ());
  show "get" (S.Customers.get ~customer:"cus_1/x" ());
  show "create, nested and large"
    (S.Customers.create
       ~body:
         (S.Customers.Create_body.make ~email:"a+b@example.com"
            ~balance:123456789012L
            ~metadata:
              (S.Customers.Create_body_metadata.Map
                 (map [ ("order", "6735"); ("note", "a&b=c") ]))
            ~preferred_locales:[ "fr"; "en" ]
            ~address:
              (S.Customers.Create_body_address.Optional_fields_customer_address
                 (S.Customers
                  .Create_body_address_optional_fields_customer_address
                  .make ~city:"Paris" ~country:"FR" ()))
            ())
       ());
  show "update, metadata and address unset"
    (S.Customers.update ~customer:"cus_1"
       ~body:
         (S.Customers.Update_body.make
            ~metadata:S.Customers.Create_body_metadata.Empty
            ~address:S.Customers.Create_body_address.Empty ())
       ());
  show "a price, with amounts in a map"
    (S.Prices.create
       ~body:
         (S.Prices.Create_body.make ~currency:"usd" ~unit_amount:100000000L
            ~product:"prod_1"
            ~currency_options:
              (map
                 [
                   ( "eur",
                     S.Prices.Create_body_currency_options_value.make
                       ~unit_amount:92000000L () );
                 ])
            ~recurring:
              (S.Prices.Create_body_recurring.make
                 ~interval:
                   (S.Prices.Create_body_recurring_interval.of_string "month")
                 ())
            ())
       ());
  show "a checkout session, a list of objects"
    (S.Checkout.create_session
       ~body:
         (S.Checkout.Create_session_body.make
            ~mode:(S.Checkout.Create_session_body_mode.of_string "payment")
            ~success_url:"https://example.com/ok"
            ~line_items:
              [
                S.Checkout.Create_session_body_line_items_item.make
                  ~price:"price_1" ~quantity:2 ();
                S.Checkout.Create_session_body_line_items_item.make
                  ~price:"price_2" ~quantity:1 ();
              ]
            ())
       ());
  show "a delete" (S.Customers.delete ~customer:"cus_1" ());
  show ~body:false "a file, to files.stripe.com"
    (S.Files.create
       ~body:
         (S.Files.Create_body.make
            ~file:
              {
                filename = Some "a.png";
                content_type = Some "image/png";
                data = "PNG";
              }
            ~purpose:(S.Files.Create_body_purpose.of_string "dispute_evidence")
            ~file_link_data:
              (S.Files.Create_body_file_link_data.make ~create:true ())
            ())
       ());
  show "a quote's PDF, from files.stripe.com" (S.Quotes.pdf ~quote:"qt_1" ());
  show "v2: a list" (S.V2_core.list_accounts ~limit:2 ~closed:true ());
  show "v2: a JSON body"
    (S.V2_core.create_account
       ~body:
         (S.V2_core.Create_account_body.make ~display_name:"Shop"
            ~contact_email:"a@example.com" ())
       ());
  show "v2: an amount in a JSON body"
    (S.V2_money_management.create_outbound_payment
       ~body:
         (S.V2_money_management.Create_outbound_payment_body.make
            ~amount:
              (S.V2_money_management.Create_outbound_payment_body_amount.make
                 ~currency:"usd" ~value:123456789012L ())
            ~from:
              (S.V2_money_management.Create_outbound_payment_body_from.make
                 ~currency:"usd" ~financial_account:"fa_1" ())
            ~to_:
              (S.V2_money_management.Create_outbound_payment_body_to.make
                 ~recipient:"acct_1" ())
            ())
       ());
  (* The same key for every attempt: prepare is called once per call, and
     a new call gets a new key. *)
  let op = S.Customers.create ~body:(S.Customers.Create_body.make ()) () in
  let key () =
    let r, _ =
      R.Retry.prepare ~rules:S.Api.retry_rules op
        (R.to_http ~base_url:(base_url op) ~auth op)
    in
    List.assoc "Idempotency-Key" r.headers
  in
  Printf.printf "== keys\ntwo calls, two keys: %b\n" (key () <> key ());
  let mine = Openapi_runtime.add_headers [ ("idempotency-key", "mine") ] op in
  let r, _ =
    R.Retry.prepare ~rules:S.Api.retry_rules mine
      (R.to_http ~base_url:(base_url mine) ~auth mine)
  in
  Printf.printf "the caller's key kept: %s\n"
    (String.concat ", "
       (List.filter_map
          (fun (k, v) ->
            if String.lowercase_ascii k = "idempotency-key" then Some v
            else None)
          r.headers))
