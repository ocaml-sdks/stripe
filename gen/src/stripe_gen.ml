(* stripe-gen SPEC OUTDIR WEBHOOKS_DIR: the library stripe_api, Stripe's
   API, from its OpenAPI specification (gen/spec/stripe.json), and the
   modules Event and Thin_event of the library stripe_webhooks, which tell
   its events apart. *)

open Openapi_gen

(* The integers that may be beyond 2^30, which an int does not hold with
   wasm_of_ocaml (31 bits) or js_of_ocaml (32), are int64s: amounts and
   balances in the currency's smallest unit (cents), Unix times that the
   specification gives no format, sizes in bytes, and the bounds of ranges
   (gt, gte...), which filter by both. The others are ints: counts,
   quantities, days, months, years, page sizes. *)
let int64_name n =
  let contains sub =
    let k = String.length sub and m = String.length n in
    let rec go i = i + k <= m && (String.sub n i k = sub || go (i + 1)) in
    go 0
  in
  (not (String.ends_with ~suffix:"_count" n))
  && (contains "amount" || contains "balance" || n = "fee"
     || String.ends_with ~suffix:"_fee" n
     || String.starts_with ~prefix:"total" n
     || String.starts_with ~prefix:"subtotal" n
     || String.ends_with ~suffix:"_at" n
     || String.ends_with ~suffix:"_date" n
     || List.mem n
          [
            "net";
            "tax";
            "cash";
            "cash_advances";
            "inbound_pending";
            "outbound_pending";
            "available";
            "card";
            "bank_account";
            "fpx";
            "value";
            "maximum";
            "minimum";
            "preset";
            "unit_cost";
            "smart_tip_threshold";
            "up_to";
            "size";
            "created";
            "date";
            "expires_on";
            "release_after";
            "current_period_end";
            "current_period_start";
            "gt";
            "gte";
            "lt";
            "lte";
            "usage_gte";
          ])

(* Stripe's own names for v2's operations ([x-stripeOperations] of their
   resources): a method (list, create, retrieve, close...) on a resource
   (v2.core.account). Ours put them together: list_accounts,
   create_account, get_account, close_account. v1's keep openapi-gen's
   names, from the method and the path. *)
let plural w =
  let n = String.length w in
  if n > 1 && w.[n - 1] = 'y' && not (String.contains "aeiou" w.[n - 2]) then
    String.sub w 0 (n - 1) ^ "ies"
  else if
    List.exists (fun s -> String.ends_with ~suffix:s w) [ "s"; "x"; "sh"; "ch" ]
  then w ^ "es"
  else w ^ "s"

let v2_names spec =
  let names = Hashtbl.create 128 and singletons = Hashtbl.create 16 in
  let member k = function `Assoc l -> List.assoc_opt k l | _ -> None in
  let str k j =
    match member k j with Some (`String s) -> Some s | _ -> None
  in
  let schemas =
    match Option.bind (member "components" spec) (member "schemas") with
    | Some (`Assoc l) -> l
    | _ -> []
  in
  List.iter
    (fun (schema, s) ->
      match member "x-stripeOperations" s with
      | Some (`List ops) ->
          (* The resource: the last part of the schema's name. *)
          let resource =
            match List.rev (String.split_on_char '.' schema) with
            | r :: _ -> r
            | [] -> schema
          in
          List.iter
            (fun o ->
              match (str "path" o, str "operation" o, str "method_name" o) with
              | Some path, Some meth, Some _
                when String.starts_with ~prefix:"/v1/" path
                     && not (String.ends_with ~suffix:"}" path) -> (
                  (* A resource of its own, one per account or parent
                     (/v1/balance): get and update it, not list and
                     create. *)
                  match str "method_type" o with
                  | Some ("retrieve" as k) | Some ("update" as k) ->
                      Hashtbl.replace singletons (meth, path) k
                  | _ -> ())
              | Some path, Some meth, Some m
                when String.starts_with ~prefix:"/v2/" path ->
                  let name =
                    match m with
                    | "list" -> "list_" ^ plural resource
                    | "retrieve" -> "get_" ^ resource
                    | "create" | "update" | "delete" -> m ^ "_" ^ resource
                    (* A custom method whose name says what it acts on
                       already: create_stream (of meter events) stays
                       create_stream, credit (a financial address credit
                       simulation) credit, recipient_verifications
                       create_recipient_verification. *)
                    | "recipient_verifications" ->
                        "create_recipient_verification"
                    | "create_stream" | "credit" -> m
                    | m -> m ^ "_" ^ resource
                  in
                  Hashtbl.replace names (meth, path) name
              | _ -> ())
            ops
      | _ -> ())
    schemas;
  (names, singletons)

(* The name of an operation on a resource of its own, as Stripe's method
   type says, after the last segment of its path unless that is the
   group: Balance.get, Tax.get_settings and Tax.update_settings, not list
   and create_setting. *)
let singleton_name ~group ~path kind =
  let verb = if kind = "retrieve" then "get" else "update" in
  match List.rev (String.split_on_char '/' path) with
  | last :: _ when last <> group -> verb ^ "_" ^ last
  | _ -> verb

let v2_group path =
  match String.split_on_char '/' path with
  | "" :: "v2" :: ns :: _ -> Some ("v2_" ^ ns)
  | _ -> None

let profile ~spec =
  let version =
    match spec with
    | `Assoc l -> (
        match List.assoc_opt "info" l with
        | Some (`Assoc i) -> (
            match List.assoc_opt "version" i with
            | Some (`String v) -> v
            | _ -> failwith "no info.version")
        | _ -> failwith "no info")
    | _ -> failwith "not an object"
  in
  let names, singletons = v2_names spec in
  let paths =
    match spec with
    | `Assoc l -> (
        match List.assoc_opt "paths" l with Some (`Assoc p) -> p | _ -> [])
    | _ -> []
  in
  (* The method of an operation object, which method_name is not given. *)
  let meth_of ~path o =
    match List.assoc_opt path paths with
    | Some (`Assoc ms) ->
        List.find_map (fun (m, o') -> if o' == o then Some m else None) ms
    | _ -> None
  in
  ( version,
    {
      Profile.stripe with
      generator = "stripe-gen";
      spec =
        Printf.sprintf "Stripe's OpenAPI specification (version %s)" version;
      (* The version of the API that the types are for: without it, the
         account's default version answers. *)
      client_headers = [ ("Stripe-Version", version) ];
      group =
        (fun ~path o ->
          match v2_group path with
          | Some g -> Some g
          | None -> Profile.stripe.group ~path o);
      method_name =
        (fun ~group ~path ~methods o ->
          let meth = meth_of ~path o in
          match
            Option.bind meth (fun m -> Hashtbl.find_opt names (m, path))
          with
          | Some n -> Some n
          | None -> (
              match
                Option.bind meth (fun m ->
                    Hashtbl.find_opt singletons (m, path))
              with
              | Some kind -> Some (singleton_name ~group ~path kind)
              | None -> Profile.stripe.method_name ~group ~path ~methods o));
      integer = `Int64;
      small_integer = (fun n -> not (int64_name n));
    } )

let rec mkdir_p d =
  if not (Sys.file_exists d) then (
    mkdir_p (Filename.dirname d);
    Sys.mkdir d 0o755)

let () =
  match Sys.argv with
  | [| _; spec; outdir; webhooks_dir |] ->
      let spec =
        Library.prepare
          (Events.related_object
             (Events.relax_changes (Html.rewrite (Yojson.Safe.from_file spec))))
      in
      let version, profile = profile ~spec in
      let events = Events.of_spec spec in
      let r =
        Library.generate ~public_name:"stripe-api"
          ~extra:
            [
              ( "events",
                (* The events' objects too, so that r.schema_module names
                   them: it knows only the schemas given here and those of
                   operations. *)
                List.sort_uniq compare
                  (List.concat_map
                     (fun (e : Events.t) ->
                       e.schema :: Option.to_list e.object_ref)
                     events) );
            ]
          ~profile ~spec ~library:"stripe_api" ()
      in
      mkdir_p outdir;
      List.iter
        (fun (f, s) ->
          Out_channel.with_open_bin (Filename.concat outdir f) (fun oc ->
              output_string oc s))
        r.files;
      List.iter
        (fun (f, (s : Normalise.skipped)) ->
          Printf.printf "  skipped %s.%s (%s %s): %s\n" f s.sk_fn s.sk_meth
            s.sk_path s.reason)
        r.skipped;
      Printf.printf
        "API version %s: %d groups, %d operations (%d skipped), %d schemas in \
         %d units\n"
        version r.groups r.operations (List.length r.skipped) r.schemas r.units;
      let write f s =
        Out_channel.with_open_bin (Filename.concat webhooks_dir f) (fun oc ->
            output_string oc s)
      in
      mkdir_p webhooks_dir;
      let mli, ml =
        Events.snapshot ~version ~module_of:r.schema_module events
      in
      write "event.mli" mli;
      write "event.ml" ml;
      let mli, ml = Events.thin ~module_of:r.schema_module events in
      write "thin_event.mli" mli;
      write "thin_event.ml" ml;
      Printf.printf "%d events\n" (List.length events);
      if r.skipped <> [] then exit 1
  | _ ->
      prerr_endline "usage: stripe-gen SPEC OUTDIR WEBHOOKS_DIR";
      exit 2
