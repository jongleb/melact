Without -typed, a literal the untyped pass nominates stays clonable, so what it nominates shows. A file that neither
clones nor names a value whose fact clones gives a call of a function of its own to a component of another file whose
.cmi says it clones the label: the literal that function returns is nominated, and the one another function of the
file returns, which reaches no clone, is not:

  $ cat > react.mli <<'EOF'
  > type element
  > val string : string -> element
  > val reason_react_is_also_in_this_build_remove_it : unit -> unit
  > EOF
  $ cat > flattened.mli <<'EOF'
  > val makeProps : children:React.element list -> ?key:string -> unit -> React.element [@@melact.cloned ["children"]]
  > EOF
  $ ocamlc -c react.mli flattened.mli
  $ cat > hinted.ml <<'EOF'
  > let hint name = ((b ~children:[ React.string name ] ()) [@JSX])
  > let aside name = ((u ~children:[ React.string name ] ()) [@JSX])
  > let make ~name = ((div ~children:[ ((Flattened.createElement ~children:[ hint name ] ()) [@JSX]); aside name ] ()) [@JSX])
  > [@@react.component]
  > EOF
  $ ocamlc -stop-after parsing -dsource -ppx './pp.exe --as-ppx' hinted.ml 2>&1 | grep -E '^let (hint|aside)|clonable'
  let hint name =
    React.clonable
  let aside name =

A function of a module of the file is followed by the path it is called by, and a function that returns what another
function of the file returns is followed into it:

  $ cat > parts.ml <<'EOF'
  > module Parts = struct
  >   let badge name = ((em ~children:[ React.string name ] ()) [@JSX])
  >   let plain name = ((s ~children:[ React.string name ] ()) [@JSX])
  > end
  > let framed name = Parts.badge name
  > let make ~name = ((div ~children:[ ((Flattened.createElement ~children:[ framed name ] ()) [@JSX]); Parts.plain name ] ()) [@JSX])
  > [@@react.component]
  > EOF
  $ ocamlc -stop-after parsing -dsource -ppx './pp.exe --as-ppx' parts.ml 2>&1 | grep -E '^ *let (badge|plain)|clonable'
      let badge name =
        React.clonable
      let plain name =
