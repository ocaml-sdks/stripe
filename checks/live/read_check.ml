(* read_check: what Stripe's API answers to requests that change nothing,
   with a test key in STRIPE_API_KEY: the balance, the first pages of
   customers and of events (v1's pages, starting_after; v2's,
   next_page_url), v1's events decoded as a webhook decodes them, and an
   unknown customer's error. *)

module S = Stripe_api

let ( let* ) = Lwt.bind
let client = Stripe_lwt.Client.from_env ()

let step name f =
  Lwt.catch
    (fun () -> Lwt.map (fun s -> Printf.printf "%-28s %s\n%!" name s) (f ()))
    (function
      | Stripe_lwt.Error e ->
          Lwt.return
            (Format.printf "%-28s error: %a@." name Openapi_runner.pp_error e)
      | e -> Lwt.fail e)

(* The sizes of the first [n] pages of a list. *)
let pages n op =
  let rec go n op acc =
    let* p = Stripe_lwt.run client op in
    let acc = List.length p.Openapi_runtime.items :: acc in
    match Openapi_runtime.next_page op p with
    | Some op when n > 1 -> go (n - 1) op acc
    | _ -> Lwt.return (List.rev acc)
  in
  let* sizes = go n op [] in
  Lwt.return
    (Printf.sprintf "pages of %s"
       (String.concat ", " (List.map string_of_int sizes)))

let main =
  let* () =
    step "balance" (fun () ->
        let* b = Stripe_lwt.run client (S.Balance.get ()) in
        Lwt.return
          (String.concat ", "
             (List.map
                (fun (a : S.Balance_amount_available.t) ->
                  Printf.sprintf "%Ld %s" a.amount a.currency)
                b.available)))
  in
  let* () =
    step "customers, 2 a page" (fun () ->
        pages 3 (S.Customers.list ~limit:2 ()))
  in
  let* () =
    step "events, 2 a page" (fun () -> pages 3 (S.Events.list ~limit:2 ()))
  in
  let* () =
    step "v2 events, 2 a page" (fun () ->
        pages 3 (S.V2_core.list_events ~limit:2 ()))
  in
  let* () =
    step
      (Printf.sprintf "events, as webhooks (types for API version %s)"
         Stripe_webhooks.api_version) (fun () ->
        (* The events' JSON, each decoded as a webhook's body. An event is
           rendered at the API version it names, the account's default:
           another version may not decode. *)
        let op = S.Events.list ~limit:5 () in
        let* body =
          Stripe_lwt.run client { op with response = Openapi_runtime.Text }
        in
        let items =
          match Openapi_runtime.decode_json Jsont.json body with
          | Ok (Jsont.Object (mems, _)) -> (
              match Jsont.Json.find_mem "data" mems with
              | Some (_, Jsont.Array (l, _)) -> l
              | _ -> [])
          | _ -> []
        in
        Lwt.return
          (String.concat ", "
             (List.map
                (fun j ->
                  match Jsont_bytesrw.encode_string Jsont.json j with
                  | Error m -> "not encoded: " ^ m
                  | Ok s -> (
                      match Stripe_webhooks.Event.decode s with
                      | Ok (_, e) -> Stripe_webhooks.Event.type_ e
                      | Error e ->
                          "error: " ^ Stripe_webhooks.Event.error_message e))
                items)))
  in
  step "an unknown customer" (fun () ->
      Lwt.catch
        (fun () ->
          let* _ =
            Stripe_lwt.run client
              (S.Customers.get ~customer:"cus_does_not_exist" ())
          in
          Lwt.return "found?!")
        (function
          | Stripe_lwt.Error
              (Openapi_runner.Status { status; kind; code; param; _ }) ->
              let o = Option.value ~default:"-" in
              Lwt.return
                (Printf.sprintf "%d %s, code %s, param %s" status (o kind)
                   (o code) (o param))
          | e -> Lwt.fail e))

let () = Lwt_main.run main
