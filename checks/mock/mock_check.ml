(* mock_check: operations against stripe-mock, Stripe's mock server, which
   answers with fixtures of each resource and rejects requests that do not
   follow the specification. Every list that needs no argument decodes,
   and requests with nested forms, lists of objects, amounts in maps and a
   file are accepted; an unknown parameter is refused, with Stripe's error.
   Run by checks/mock/run.sh, which starts stripe-mock. *)

module S = Stripe_api

(* A map from a list (String_map.of_list needs OCaml 5.1). *)
let map l =
  List.fold_left
    (fun m (k, v) -> Openapi_runtime.String_map.add k v m)
    Openapi_runtime.String_map.empty l

let ( let* ) = Lwt.bind
let client = Stripe_lwt.Client.from_env ()
let failures = ref 0

(* stripe-mock 0.207.0's fixtures are of an older version of the API
   (2026-09-30.endive) than our types (2026-11-18.endive), which require
   members that these lack: Product's type, Subscription_item's plan,
   Dispute_evidence_details' submission_method and Portal_features'
   subscription_pause. *)
let known =
  [
    "Billing_portal.list_configurations";
    "Disputes.list";
    "Products.list";
    "Subscriptions.list";
  ]

let step name f =
  Lwt.catch
    (fun () ->
      Lwt.map
        (fun s ->
          if List.mem name known then
            Printf.printf "%-44s %s (decodes now: remove it from known)\n%!"
              name s
          else Printf.printf "%-44s %s\n%!" name s)
        (f ()))
    (function
      | Stripe_lwt.Error e when List.mem name known ->
          Lwt.return
            (Format.printf "%-44s known: %a@." name Openapi_runner.pp_error e)
      | Stripe_lwt.Error e ->
          incr failures;
          Lwt.return
            (Format.printf "%-44s error: %a@." name Openapi_runner.pp_error e)
      | e -> Lwt.fail e)

let count op =
  let* p = Stripe_lwt.run client op in
  Lwt.return (Printf.sprintf "%d" (List.length p.Openapi_runtime.items))

let lists =
  [
    ("Accounts.list", fun () -> count (S.Accounts.list ()));
    ("Apple_pay.list_domains", fun () -> count (S.Apple_pay.list_domains ()));
    ("Application_fees.list", fun () -> count (S.Application_fees.list ()));
    ("Apps.list_installs", fun () -> count (S.Apps.list_installs ()));
    ( "Balance_transactions.list",
      fun () -> count (S.Balance_transactions.list ()) );
    ("Billing.list_alerts", fun () -> count (S.Billing.list_alerts ()));
    ( "Billing.list_credit_balance_transactions",
      fun () -> count (S.Billing.list_credit_balance_transactions ()) );
    ( "Billing.list_credit_grants",
      fun () -> count (S.Billing.list_credit_grants ()) );
    ( "Billing.list_feedback_options",
      fun () -> count (S.Billing.list_feedback_options ()) );
    ("Billing.list_meters", fun () -> count (S.Billing.list_meters ()));
    ( "Billing_portal.list_configurations",
      fun () -> count (S.Billing_portal.list_configurations ()) );
    ("Charges.list", fun () -> count (S.Charges.list ()));
    ("Checkout.list_sessions", fun () -> count (S.Checkout.list_sessions ()));
    ("Climate.list_orders", fun () -> count (S.Climate.list_orders ()));
    ("Climate.list_products", fun () -> count (S.Climate.list_products ()));
    ("Climate.list_suppliers", fun () -> count (S.Climate.list_suppliers ()));
    ("Country_specs.list", fun () -> count (S.Country_specs.list ()));
    ("Coupons.list", fun () -> count (S.Coupons.list ()));
    ("Credit_notes.list", fun () -> count (S.Credit_notes.list ()));
    ("Customers.list", fun () -> count (S.Customers.list ()));
    ("Disputes.list", fun () -> count (S.Disputes.list ()));
    ( "Entitlements.list_features",
      fun () -> count (S.Entitlements.list_features ()) );
    ("Events.list", fun () -> count (S.Events.list ()));
    ("Exchange_rates.list", fun () -> count (S.Exchange_rates.list ()));
    ("File_links.list", fun () -> count (S.File_links.list ()));
    ("Files.list", fun () -> count (S.Files.list ()));
    ( "Financial_connections.list_accounts",
      fun () -> count (S.Financial_connections.list_accounts ()) );
    ("Forwarding.list_requests", fun () -> count (S.Forwarding.list_requests ()));
    ( "Identity.list_verification_reports",
      fun () -> count (S.Identity.list_verification_reports ()) );
    ( "Identity.list_verification_sessions",
      fun () -> count (S.Identity.list_verification_sessions ()) );
    ("Invoice_payments.list", fun () -> count (S.Invoice_payments.list ()));
    ( "Invoice_rendering_templates.list",
      fun () -> count (S.Invoice_rendering_templates.list ()) );
    ("Invoiceitems.list", fun () -> count (S.Invoiceitems.list ()));
    ("Invoices.list", fun () -> count (S.Invoices.list ()));
    ( "Issuing.list_authorizations",
      fun () -> count (S.Issuing.list_authorizations ()) );
    ("Issuing.list_cardholders", fun () -> count (S.Issuing.list_cardholders ()));
    ("Issuing.list_cards", fun () -> count (S.Issuing.list_cards ()));
    ("Issuing.list_disputes", fun () -> count (S.Issuing.list_disputes ()));
    ( "Issuing.list_personalization_designs",
      fun () -> count (S.Issuing.list_personalization_designs ()) );
    ( "Issuing.list_physical_bundles",
      fun () -> count (S.Issuing.list_physical_bundles ()) );
    ( "Issuing.list_transactions",
      fun () -> count (S.Issuing.list_transactions ()) );
    ("Payment_intents.list", fun () -> count (S.Payment_intents.list ()));
    ("Payment_links.list", fun () -> count (S.Payment_links.list ()));
    ( "Payment_method_configurations.list",
      fun () -> count (S.Payment_method_configurations.list ()) );
    ( "Payment_method_domains.list",
      fun () -> count (S.Payment_method_domains.list ()) );
    ("Payment_methods.list", fun () -> count (S.Payment_methods.list ()));
    ("Payment_records.list", fun () -> count (S.Payment_records.list ()));
    ("Payouts.list", fun () -> count (S.Payouts.list ()));
    ("Plans.list", fun () -> count (S.Plans.list ()));
    ("Prices.list", fun () -> count (S.Prices.list ()));
    ( "Product_catalog.list_trial_offers",
      fun () -> count (S.Product_catalog.list_trial_offers ()) );
    ("Products.list", fun () -> count (S.Products.list ()));
    ("Promotion_codes.list", fun () -> count (S.Promotion_codes.list ()));
    ("Quotes.list", fun () -> count (S.Quotes.list ()));
    ( "Radar.list_early_fraud_warnings",
      fun () -> count (S.Radar.list_early_fraud_warnings ()) );
    ("Radar.list_value_lists", fun () -> count (S.Radar.list_value_lists ()));
    ("Refunds.list", fun () -> count (S.Refunds.list ()));
    ( "Reporting.list_report_runs",
      fun () -> count (S.Reporting.list_report_runs ()) );
    ("Reviews.list", fun () -> count (S.Reviews.list ()));
    ("Setup_intents.list", fun () -> count (S.Setup_intents.list ()));
    ("Shipping_rates.list", fun () -> count (S.Shipping_rates.list ()));
    ( "Sigma.list_scheduled_query_runs",
      fun () -> count (S.Sigma.list_scheduled_query_runs ()) );
    ("Subscriptions.list", fun () -> count (S.Subscriptions.list ()));
    ("Tax.list_registrations", fun () -> count (S.Tax.list_registrations ()));
    ("Tax_codes.list", fun () -> count (S.Tax_codes.list ()));
    ("Tax_ids.list", fun () -> count (S.Tax_ids.list ()));
    ("Tax_rates.list", fun () -> count (S.Tax_rates.list ()));
    ( "Terminal.list_configurations",
      fun () -> count (S.Terminal.list_configurations ()) );
    ("Terminal.list_locations", fun () -> count (S.Terminal.list_locations ()));
    ("Terminal.list_readers", fun () -> count (S.Terminal.list_readers ()));
    ("Topups.list", fun () -> count (S.Topups.list ()));
    ("Transfers.list", fun () -> count (S.Transfers.list ()));
    ( "Treasury.list_financial_accounts",
      fun () -> count (S.Treasury.list_financial_accounts ()) );
    ("Webhook_endpoints.list", fun () -> count (S.Webhook_endpoints.list ()));
  ]

let main =
  let* () = Lwt_list.iter_s (fun (name, f) -> step name f) lists in
  let* () =
    step "Customers.create, nested" (fun () ->
        let* c =
          Stripe_lwt.run client
            (S.Customers.create
               ~body:
                 (S.Customers.Create_body.make ~email:"a+b@example.com"
                    ~balance:123456789012L
                    ~metadata:
                      (S.Customers.Create_body_metadata.Map
                         (map [ ("order", "6735") ]))
                    ~preferred_locales:[ "fr"; "en" ]
                    ~address:
                      (S.Customers.Create_body_address
                       .Optional_fields_customer_address
                         (S.Customers
                          .Create_body_address_optional_fields_customer_address
                          .make ~city:"Paris" ~country:"FR" ()))
                    ())
               ())
        in
        Lwt.return c.id)
  in
  let* () =
    step "Customers.update, metadata unset" (fun () ->
        let* c =
          Stripe_lwt.run client
            (S.Customers.update ~customer:"cus_123"
               ~body:
                 (S.Customers.Update_body.make
                    ~metadata:S.Customers.Create_body_metadata.Empty ())
               ())
        in
        Lwt.return c.id)
  in
  let* () =
    step "Customers.get" (fun () ->
        let* c =
          Stripe_lwt.run client
            (S.Customers.get ~customer:"cus_123" ~expand:[ "default_source" ] ())
        in
        Lwt.return
          (match c with
          | S.Customers.Get_response.Customer c -> "customer " ^ c.id
          | Deleted_customer d -> "deleted " ^ d.id
          | Other _ -> "other?!"))
  in
  let* () =
    step "Customers.delete" (fun () ->
        let* d =
          Stripe_lwt.run client (S.Customers.delete ~customer:"cus_123" ())
        in
        Lwt.return (Printf.sprintf "%s deleted: %b" d.id d.deleted))
  in
  let* () =
    step "Customers.search" (fun () ->
        let* p =
          Stripe_lwt.run client
            (S.Customers.search ~query:"email:'a@example.com'" ())
        in
        Lwt.return (Printf.sprintf "%d" (List.length p.items)))
  in
  let* () =
    step "Customers.list, all pages" (fun () ->
        let* l = Stripe_lwt.all client (S.Customers.list ~limit:2 ()) in
        Lwt.return (Printf.sprintf "%d" (List.length l)))
  in
  let* () =
    step "Prices.create, amounts in a map" (fun () ->
        let* p =
          Stripe_lwt.run client
            (S.Prices.create
               ~body:
                 (S.Prices.Create_body.make ~currency:"usd"
                    ~unit_amount:100000000L ~product:"prod_1"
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
                           (S.Prices.Create_body_recurring_interval.of_string
                              "month")
                         ())
                    ())
               ())
        in
        Lwt.return p.id)
  in
  let* () =
    step "Checkout.create_session, line items" (fun () ->
        let* s =
          Stripe_lwt.run client
            (S.Checkout.create_session
               ~body:
                 (S.Checkout.Create_session_body.make
                    ~mode:
                      (S.Checkout.Create_session_body_mode.of_string "payment")
                    ~success_url:"https://example.com/ok"
                    ~line_items:
                      [
                        S.Checkout.Create_session_body_line_items_item.make
                          ~price:"price_1" ~quantity:2 ();
                      ]
                    ())
               ())
        in
        Lwt.return s.id)
  in
  let* () =
    step "Files.create, multipart" (fun () ->
        let* f =
          Stripe_lwt.run client
            (S.Files.create
               ~body:
                 (S.Files.Create_body.make
                    ~file:
                      {
                        filename = Some "a.png";
                        content_type = Some "image/png";
                        data = "PNG";
                      }
                    ~purpose:
                      (S.Files.Create_body_purpose.of_string "dispute_evidence")
                    ~file_link_data:
                      (S.Files.Create_body_file_link_data.make ~create:true ())
                    ())
               ())
        in
        Lwt.return f.id)
  in
  let* () =
    (* An unknown parameter: Stripe's error, with the parameter at fault. *)
    let op = S.Customers.list () in
    Lwt.catch
      (fun () ->
        let* _ =
          Stripe_lwt.run client { op with query = ("bogus", "1") :: op.query }
        in
        incr failures;
        Lwt.return (print_endline "unknown parameter: accepted?!"))
      (function
        | Stripe_lwt.Error (Openapi_runner.Status { status; kind; param; _ }) ->
            Lwt.return
              (Printf.printf "%-44s refused: %d %s, param %s\n"
                 "unknown parameter" status
                 (Option.value kind ~default:"-")
                 (Option.value param ~default:"-"))
        | e -> Lwt.fail e)
  in
  Printf.printf "%d failures\n" !failures;
  if !failures > 0 then exit 1;
  Lwt.return_unit

let () = Lwt_main.run main
