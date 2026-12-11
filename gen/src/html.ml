(* Stripe's descriptions mix Markdown with a little HTML: paragraphs, code,
   links (often relative to docs.stripe.com), emphasis and lists. [to_markdown]
   rewrites these tags as Markdown, which openapi-gen turns into odoc. Other
   tags stay as they are, since they are placeholders such as <currency>
   or <amount>, which openapi-gen prints as text. *)

let docs = "https://docs.stripe.com"

(* The value of the attribute [name] in the inside of a tag ([a href="x"]). *)
let attribute name inside =
  let key = name ^ "=\"" in
  let k = String.length key and n = String.length inside in
  let rec find i =
    if i + k > n then None
    else if String.sub inside i k = key then
      match String.index_from_opt inside (i + k) '"' with
      | Some j -> Some (String.sub inside (i + k) (j - i - k))
      | None -> None
    else find (i + 1)
  in
  find 0

let entities =
  [
    ("&mdash;", "—");
    ("&nbsp;", " ");
    ("&lt;", "<");
    ("&gt;", ">");
    ("&quot;", "\"");
    ("&#39;", "'");
    ("&amp;", "&");
  ]

let decode_entities s =
  List.fold_left
    (fun s (e, r) ->
      if not (String.contains s '&') then s
      else String.concat r (Str.split_delim (Str.regexp_string e) s))
    s entities

(* Markdown links relative to docs.stripe.com: [text](/docs/x). *)
let absolute_links s =
  if not (String.contains s '/') then s
  else
    String.concat
      ("](" ^ docs ^ "/")
      (Str.split_delim (Str.regexp_string "](/") s)

let to_markdown s =
  let s = absolute_links s in
  if not (String.contains s '<') then decode_entities s
  else
    let b = Buffer.create (String.length s) and n = String.length s in
    (* The destinations of the links open at this point. *)
    let links = ref [] in
    let rec go i =
      if i < n then
        if s.[i] = '<' then (
          match String.index_from_opt s i '>' with
          | None -> Buffer.add_substring b s i (n - i)
          | Some j ->
              let inside = String.sub s (i + 1) (j - i - 1) in
              let name =
                let l = String.lowercase_ascii inside in
                let e =
                  match String.index_opt l ' ' with
                  | Some k -> k
                  | None -> String.length l
                in
                let t = String.sub l 0 e in
                if String.ends_with ~suffix:"/" t then
                  String.sub t 0 (String.length t - 1)
                else t
              in
              let known =
                match name with
                | "p" ->
                    Buffer.add_string b "\n\n";
                    true
                | "/p" | "ul" | "/ul" | "ol" | "/ol" ->
                    Buffer.add_string b "\n\n";
                    true
                | "li" ->
                    Buffer.add_string b "\n- ";
                    true
                | "/li" -> true
                | "br" ->
                    Buffer.add_string b "\n\n";
                    true
                | "code" | "/code" ->
                    Buffer.add_char b '`';
                    true
                | "strong" | "/strong" | "b" | "/b" ->
                    Buffer.add_string b "**";
                    true
                | "em" | "/em" | "i" | "/i" ->
                    Buffer.add_char b '*';
                    true
                | "a" -> (
                    match attribute "href" inside with
                    | Some href ->
                        let href =
                          if String.length href > 0 && href.[0] = '/' then
                            docs ^ href
                          else href
                        in
                        links := Some href :: !links;
                        Buffer.add_char b '[';
                        true
                    | None ->
                        links := None :: !links;
                        true)
                | "/a" -> (
                    match !links with
                    | Some href :: rest ->
                        links := rest;
                        Buffer.add_string b ("](" ^ href ^ ")");
                        true
                    | None :: rest ->
                        links := rest;
                        true
                    | [] -> false)
                | _ -> false
              in
              if not known then Buffer.add_substring b s i (j - i + 1);
              go (j + 1))
        else (
          Buffer.add_char b s.[i];
          go (i + 1))
    in
    go 0;
    decode_entities (String.trim (Buffer.contents b))

(* Every description and summary of the specification, rewritten. *)
let rec rewrite (j : Yojson.Safe.t) : Yojson.Safe.t =
  match j with
  | `Assoc l ->
      `Assoc
        (List.map
           (fun (k, v) ->
             match (k, v) with
             | ("description" | "summary"), `String s ->
                 (k, `String (to_markdown s))
             (* Values, not descriptions. *)
             | ( ( "example" | "examples" | "default" | "enum"
                 | "x-stripeDocsSamples" ),
                 _ ) ->
                 (k, v)
             | _ -> (k, rewrite v))
           l)
  | `List l -> `List (List.map rewrite l)
  | j -> j
