module Event = Event
module Thin_event = Thin_event

let default_tolerance = 300.
let api_version = Event.api_version
let hmac ~secret s = Openapi_runtime.Sha256.(to_hex (hmac ~key:secret s))

(* Times are floats: an int does not hold them with wasm_of_ocaml (31
   bits). The signed text has the header's time as written. *)
let signature ~secret ~timestamp body =
  let t = Printf.sprintf "%.0f" timestamp in
  Printf.sprintf "t=%s,v1=%s" t (hmac ~secret (t ^ "." ^ body))

(* The header's items: t=TIME, v1=HEX (maybe several), v0=... *)
let items header =
  List.filter_map
    (fun item ->
      match String.index_opt item '=' with
      | Some i ->
          Some
            ( String.trim (String.sub item 0 i),
              String.trim (String.sub item (i + 1) (String.length item - i - 1))
            )
      | None -> None)
    (String.split_on_char ',' header)

let verify ~secret ?(tolerance = default_tolerance) ~now ~signature body =
  let items = items signature in
  let digits s =
    s <> "" && String.for_all (function '0' .. '9' -> true | _ -> false) s
  in
  match List.assoc_opt "t" items with
  | Some t when digits t -> (
      match
        List.filter_map
          (fun (k, v) ->
            if k = "v1" then Some (String.lowercase_ascii v) else None)
          items
      with
      | [] -> Error "the signature has no v1 signature"
      | v1s ->
          let expected = hmac ~secret (t ^ "." ^ body) in
          (* Compared in a time that does not depend on where the strings
             differ. *)
          if not (List.exists (Openapi_runtime.Sha256.equal expected) v1s) then
            Error "no v1 signature matches the body and the secret"
          else
            let t = Float.of_string t in
            if t < now -. tolerance then
              Error
                (Printf.sprintf
                   "the signature is %.0f seconds old, more than the tolerance \
                    (%.0f s)"
                   (now -. t) tolerance)
            else Ok ())
  | _ -> Error "the signature has no timestamp (t=)"

type 'e error = Signature of string | Payload of 'e

let error_message payload = function
  | Signature m -> "signature refused: " ^ m
  | Payload e -> payload e

let checked ~secret ?tolerance ~now ~signature body decode =
  match verify ~secret ?tolerance ~now ~signature body with
  | Error m -> Error (Signature m)
  | Ok () -> Result.map_error (fun e -> Payload e) (decode body)

let event ~secret ?tolerance ~now ~signature body =
  checked ~secret ?tolerance ~now ~signature body Event.decode

let notification ~secret ?tolerance ~now ~signature body =
  checked ~secret ?tolerance ~now ~signature body Thin_event.notification
