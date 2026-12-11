(* Stripe's events, as its specification describes them: a schema per type
   of event, with [x-stripeEvent]. *)

type kind =
  | Snapshot  (** v1's: the schema is the event's [data], [{object}]. *)
  | Thin
      (** v2's: the schema is the whole event, as GET /v2/core/events/ID returns it. *)

type t = {
  typ : string;
  schema : string;
  kind : kind;
  doc : string option;
  object_ref : string option;
}

let of_spec spec =
  let member k = function `Assoc l -> List.assoc_opt k l | _ -> None in
  let str k j =
    match member k j with Some (`String s) -> Some s | _ -> None
  in
  let schemas =
    match Option.bind (member "components" spec) (member "schemas") with
    | Some (`Assoc l) -> l
    | _ -> []
  in
  List.filter_map
    (fun (schema, s) ->
      match member "x-stripeEvent" s with
      | Some e -> (
          match str "type" e with
          | Some typ ->
              let kind =
                if str "kind" e = Some "thin" then Thin else Snapshot
              in
              let object_ref =
                match Option.bind (member "properties" s) (member "object") with
                | Some o -> (
                    match str "$ref" o with
                    | Some r
                      when String.starts_with ~prefix:"#/components/schemas/" r
                      ->
                        Some (String.sub r 21 (String.length r - 21))
                    | _ -> None)
                | None -> None
              in
              Some { typ; schema; kind; doc = str "description" s; object_ref }
          | None -> None)
      | None -> None)
    schemas
  |> List.sort (fun a b -> compare a.typ b.typ)

(* A correction of the specification: the [changes] of v2's events
   require [before] and [after], which are null for creations and
   deletions (their description says), and absent in Stripe's own samples
   ([changes: {}]). They are optional and nullable here. *)
let relax_changes spec =
  let open Yojson.Safe.Util in
  let fix_changes = function
    | `Assoc c ->
        `Assoc
          (List.filter_map
             (fun (k, v) ->
               match (k, v) with
               | "required", _ -> None
               | "properties", `Assoc ps ->
                   Some
                     ( k,
                       `Assoc
                         (List.map
                            (fun (n, p) ->
                              match p with
                              | `Assoc l when n = "before" || n = "after" ->
                                  ( n,
                                    `Assoc
                                      (("nullable", `Bool true)
                                      :: List.remove_assoc "nullable" l) )
                              | p -> (n, p))
                            ps) )
               | _ -> Some (k, v))
             c)
    | j -> j
  in
  let fix_schema s =
    match s with
    | `Assoc l
      when member "x-stripeEvent" s <> `Null
           && member "x-stripeEvent" s |> member "kind" = `String "thin" ->
        `Assoc
          (List.map
             (fun (k, v) ->
               match (k, v) with
               | "properties", `Assoc ps ->
                   ( k,
                     `Assoc
                       (List.map
                          (fun (n, p) ->
                            if n = "changes" then (n, fix_changes p) else (n, p))
                          ps) )
               | _ -> (k, v))
             l)
    | s -> s
  in
  match spec with
  | `Assoc top ->
      `Assoc
        (List.map
           (fun (k, v) ->
             match (k, v) with
             | "components", `Assoc cs ->
                 ( k,
                   `Assoc
                     (List.map
                        (fun (ck, cv) ->
                          match (ck, cv) with
                          | "schemas", `Assoc ss ->
                              ( ck,
                                `Assoc
                                  (List.map
                                     (fun (n, s) -> (n, fix_schema s))
                                     ss) )
                          | _ -> (ck, cv))
                        cs) )
             | _ -> (k, v))
           top)
  | j -> j

(* Another: the notification of a thin event, which v2.core.event
   describes, has a related_object (the object the event is about), which
   that schema lacks. Each thin event's schema has one, whose type is that
   event's only (an enum of one value): the notification's, for any event,
   has a string. Its id may be null (7 of the events). *)
let related_object spec =
  let str d =
    `Assoc [ ("type", `String "string"); ("description", `String d) ]
  in
  let related =
    `Assoc
      [
        ("description", `String "The object that the event is about.");
        ("type", `String "object");
        ( "properties",
          `Assoc
            [
              ( "id",
                `Assoc
                  [
                    ("type", `String "string");
                    ("nullable", `Bool true);
                    ( "description",
                      `String
                        "Unique identifier for the object relevant to the \
                         event." );
                  ] );
              ( "type",
                str
                  "Object tag of the resource relevant to the event, such as \
                   `v2.core.account`." );
              ("url", str "URL to retrieve the resource.");
            ] );
        ("required", `List [ `String "id"; `String "type"; `String "url" ]);
      ]
  in
  let add = function
    | `Assoc l ->
        `Assoc
          (List.map
             (fun (k, v) ->
               match (k, v) with
               | "properties", `Assoc ps
                 when not (List.mem_assoc "related_object" ps) ->
                   (k, `Assoc (ps @ [ ("related_object", related) ]))
               | _ -> (k, v))
             l)
    | j -> j
  in
  let rec map_path path f j =
    match (path, j) with
    | [], j -> f j
    | k :: rest, `Assoc l ->
        `Assoc
          (List.map
             (fun (k', v) ->
               if k' = k then (k', map_path rest f v) else (k', v))
             l)
    | _, j -> j
  in
  map_path [ "components"; "schemas"; "v2.core.event" ] add spec

(* ---------------------------------------------------------------------- *)
(* The modules Event (snapshot events) and Thin_event (v2's) of the
   library stripe_webhooks. [module_of] gives a schema's module in
   Stripe_api. *)

open Openapi_gen

(* customer.subscription.created: Customer_subscription_created;
   v2.core.account[requirements].updated:
   V2_core_account_requirements_updated. *)
let constructor typ =
  let b = Buffer.create (String.length typ) in
  let sep = ref false in
  String.iter
    (fun c ->
      match c with
      | 'a' .. 'z' | '0' .. '9' ->
          if !sep && Buffer.length b > 0 then Buffer.add_char b '_';
          sep := false;
          Buffer.add_char b c
      | _ -> sep := true)
    typ;
  "`" ^ String.capitalize_ascii (Buffer.contents b)

(* The doc comment of an event's constructor: its type, and its
   description when the text lexes in a comment. *)
let doc typ s =
  match Option.bind s Markdown_odoc.convert with
  | Some d when Markdown_odoc.comment_safe d ->
      Printf.sprintf "\n      (** [%s]: %s *)" typ d
  | _ -> Printf.sprintf "  (** [%s] *)" typ

let header =
  "(* Generated by stripe-gen from Stripe's OpenAPI specification: do not \
   edit. *)\n\n"

let common_ml =
  "type error = Not_json of string | Invalid of { json : Jsont.json; message : \
   string }\n\n\
   let error_message = function\n\
  \  | Not_json m -> \"the payload is not JSON: \" ^ m\n\
  \  | Invalid { message; _ } -> message\n\n\
   (* A payload that does not decode keeps its JSON, if it is JSON. *)\n\
   let payload codec body f =\n\
  \  match Openapi_runtime.decode_json codec body with\n\
  \  | Ok v -> Ok (f v)\n\
  \  | Error message -> (\n\
  \      match Openapi_runtime.decode_json Jsont.json body with\n\
  \      | Ok json -> Error (Invalid { json; message })\n\
  \      | Error m -> Error (Not_json m))\n\n"

let common_mli what =
  Printf.sprintf
    "(** Why a payload does not decode. *)\n\
     type error =\n\
    \  | Not_json of string  (** The payload is not JSON: why. *)\n\
    \  | Invalid of { json : Jsont.json; message : string }\n\
    \      (** The payload is JSON, but not of the shape that Stripe's\n\
    \          specification gives for %s, as when an event comes from\n\
    \          another version of the API: the payload, to read it another\n\
    \          way, and why it does not decode. *)\n\n\
     val error_message : error -> string\n\
     (** [error_message e] says why the payload does not decode, in one line. \
     *)\n\n"
    what

let snapshot ~version ~module_of (events : t list) =
  let events = List.filter (fun e -> e.kind = Snapshot) events in
  let m name =
    match module_of name with
    | Some m -> "Stripe_api." ^ m
    | None -> failwith ("no module for " ^ name)
  in
  (* The constructor's argument: the event's object when it is of one
     type, else the event's data. *)
  let arg e = match e.object_ref with Some r -> m r | None -> m e.schema in
  let mli = Buffer.create 65536 and ml = Buffer.create 65536 in
  Buffer.add_string mli header;
  Buffer.add_string ml header;
  Buffer.add_string mli
    "(** The events that Stripe sends to webhook endpoints, of API v1 \
     (\"snapshot\"\n\
    \    events): one case per type of event, with the object it is about,\n\
    \    as it was when the event happened. *)\n\n\
     type t = [\n";
  Buffer.add_string ml "type t = [\n";
  List.iter
    (fun e ->
      let d =
        match e.object_ref with
        | Some _ -> e.doc
        | None ->
            Some
              (Option.value e.doc ~default:""
              ^ " Its argument is the event's data, whose `object_` is one of \
                 several types of objects.")
      in
      Printf.bprintf mli "  | %s of %s.t%s\n" (constructor e.typ) (arg e)
        (doc e.typ d);
      Printf.bprintf ml "  | %s of %s.t\n" (constructor e.typ) (arg e))
    events;
  Buffer.add_string mli
    "  | `Other of string * Jsont.json\n\
    \      (** An event that these bindings do not know: its type and its\n\
    \          [data]. *)\n\
     ]\n\n";
  Buffer.add_string mli (common_mli "its type of event");
  Buffer.add_string mli
    "val decode : string -> (Stripe_api.Event.t * t, error) result\n\
     (** [decode body] is the event that a webhook's request carries in its\n\
    \    body (check its signature first: {!Stripe_webhooks.event} does\n\
    \    both): the event itself, whose [data] is JSON, and its typed object.\n\
    \    An event of a type that these bindings do not know is [`Other]. A\n\
    \    payload that does not decode is an [Error], which keeps the payload's\n\
    \    JSON when it is JSON. *)\n\n\
     val type_ : t -> string\n\
     (** [type_ e] is [e]'s type, such as [\"customer.created\"]. *)\n\n\
     val api_version : string\n\
     (** The version of Stripe's API that these types are for. *)\n";
  Buffer.add_string ml "  | `Other of string * Jsont.json\n]\n\n";
  Printf.bprintf ml "let api_version = %S\n\n" version;
  Buffer.add_string ml common_ml;
  Buffer.add_string ml
    "(* The event's type, without decoding the rest. *)\n\
     let type_jsont = Jsont.Object.(map Fun.id |> mem \"type\" Jsont.string \
     ~enc:Fun.id |> skip_unknown |> finish)\n\n\
     (* The codec of a whole event that reads its data. *)\n\
     let data codec = Jsont.Object.(map Fun.id |> mem \"data\" codec \
     ~enc:Fun.id |> skip_unknown |> finish)\n\n\
     let typed typ body =\n\
    \  match typ with\n";
  List.iter
    (fun e ->
      match e.object_ref with
      | Some _ ->
          Printf.bprintf ml
            "  | %S -> payload (data %s.jsont) body (fun (d : %s.t) -> %s \
             d.object_)\n"
            e.typ (m e.schema) (m e.schema) (constructor e.typ)
      | None ->
          Printf.bprintf ml
            "  | %S -> payload (data %s.jsont) body (fun d -> %s d)\n" e.typ
            (m e.schema) (constructor e.typ))
    events;
  Buffer.add_string ml
    "  | t -> payload (data Jsont.json) body (fun j -> `Other (t, j))\n\n\
     (* The event's API version, which renders its object. *)\n\
     let version_of = function\n\
    \  | Jsont.Object (mems, _) -> (\n\
    \      match Jsont.Json.find_mem \"api_version\" mems with Some (_, \
     Jsont.String (v, _)) -> Some v | _ -> None)\n\
    \  | _ -> None\n\n\
     let decode body =\n\
    \  match payload type_jsont body Fun.id with\n\
    \  | Error e -> Error e\n\
    \  | Ok typ -> (\n\
    \      match typed typ body with\n\
    \      | Error (Invalid { json; message }) ->\n\
    \          let message =\n\
    \            match version_of json with\n\
    \            | Some v when v <> api_version ->\n\
    \                Printf.sprintf \"%s (the event is of API version %s, and \
     these types are for %s)\" message v api_version\n\
    \            | _ -> message\n\
    \          in\n\
    \          Error (Invalid { json; message })\n\
    \      | Error e -> Error e\n\
    \      | Ok v -> payload Stripe_api.Event.jsont body (fun event -> (event, \
     v)))\n\n\
     let type_ = function\n";
  List.iter
    (fun e -> Printf.bprintf ml "  | %s _ -> %S\n" (constructor e.typ) e.typ)
    events;
  Buffer.add_string ml "  | `Other (t, _) -> t\n";
  (Buffer.contents mli, Buffer.contents ml)

let thin ~module_of (events : t list) =
  let events = List.filter (fun e -> e.kind = Thin) events in
  let m name =
    match module_of name with
    | Some m -> "Stripe_api." ^ m
    | None -> failwith ("no module for " ^ name)
  in
  let mli = Buffer.create 65536 and ml = Buffer.create 65536 in
  Buffer.add_string mli header;
  Buffer.add_string ml header;
  Buffer.add_string mli
    "(** The events of API v2 (\"thin\" events). A webhook's request carries\n\
    \    a notification of one ({!Stripe_webhooks.Thin_event.notification}):\n\
    \    its id, type and the object it is about, without the object or the\n\
    \    event's details. {!Stripe_webhooks.Thin_event.get} fetches\n\
    \    the whole event, of one case per type of event. *)\n\n\
     type t = [\n";
  Buffer.add_string ml "type t = [\n";
  List.iter
    (fun e ->
      Printf.bprintf mli "  | %s of %s.t%s\n" (constructor e.typ) (m e.schema)
        (doc e.typ e.doc);
      Printf.bprintf ml "  | %s of %s.t\n" (constructor e.typ) (m e.schema))
    events;
  Buffer.add_string mli
    "  | `Other of string * Jsont.json\n\
    \      (** An event that these bindings do not know: its type and the\n\
    \          whole event. *)\n\
     ]\n\n";
  Buffer.add_string mli (common_mli "its type of event");
  Buffer.add_string mli
    "val notification : string -> (Stripe_api.V2_core_event.t, error) result\n\
     (** [notification body] is the notification of an event that a\n\
    \    webhook's request carries in its body (check its signature first:\n\
    \    {!Stripe_webhooks.notification} does both). *)\n\n\
     val jsont : t Jsont.t\n\
     (** The codec of a whole event, by its type. *)\n\n\
     val decode : string -> (t, error) result\n\
     (** [decode body] is a whole event, as [GET /v2/core/events/ID] returns\n\
    \    it. An event of a type that these bindings do not know is [`Other]. \
     *)\n\n\
     val get : id:string -> t Openapi_runtime.op\n\
     (** [get ~id] fetches the event [id] ({!Stripe_api.V2_core.get_event}),\n\
    \    decoded by its type. *)\n\n\
     val type_ : t -> string\n\
     (** [type_ e] is [e]'s type, such as [\"v2.core.account.closed\"]. *)\n";
  Buffer.add_string ml "  | `Other of string * Jsont.json\n]\n\n";
  Buffer.add_string ml common_ml;
  Buffer.add_string ml
    "let notification body = payload Stripe_api.V2_core_event.jsont body \
     Fun.id\n\n\
     let dec codec json = match Jsont.Json.decode' codec json with Ok v -> v | \
     Error e -> raise (Jsont.Error e)\n\
     let enc codec v = match Jsont.Json.encode' codec v with Ok j -> j | Error \
     e -> raise (Jsont.Error e)\n\n\
     let type_of json =\n\
    \  match json with\n\
    \  | Jsont.Object (mems, _) -> ( match Jsont.Json.find_mem \"type\" mems \
     with Some (_, Jsont.String (s, _)) -> s | _ -> \"\")\n\
    \  | _ -> \"\"\n\n\
     let jsont =\n\
    \  Jsont.map ~kind:\"v2 event\"\n\
    \    ~dec:(fun json ->\n\
    \      match type_of json with\n";
  List.iter
    (fun e ->
      Printf.bprintf ml "      | %S -> %s (dec %s.jsont json)\n" e.typ
        (constructor e.typ) (m e.schema))
    events;
  Buffer.add_string ml "      | t -> `Other (t, json))\n    ~enc:(function\n";
  List.iter
    (fun e ->
      Printf.bprintf ml "      | %s v -> enc %s.jsont v\n" (constructor e.typ)
        (m e.schema))
    events;
  Buffer.add_string ml
    "      | `Other (_, json) -> json)\n\
    \    Jsont.json\n\n\
     let decode body = payload jsont body Fun.id\n\n\
     let get ~id = { (Stripe_api.V2_core.get_event ~id ()) with \
     Openapi_runtime.response = Openapi_runtime.Json jsont }\n\n\
     let type_ = function\n";
  List.iter
    (fun e -> Printf.bprintf ml "  | %s _ -> %S\n" (constructor e.typ) e.typ)
    events;
  Buffer.add_string ml "  | `Other (t, _) -> t\n";
  (Buffer.contents mli, Buffer.contents ml)
