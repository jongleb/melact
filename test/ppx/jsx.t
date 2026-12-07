A static tree becomes one template and one hoisted element:

  $ cat > static.ml <<'EOF'
  > let header = ((header ~className:"top" ~children:[ ((h1 ~children:[ React.string "Hi & <bye>" ] ()) [@JSX]) ] ()) [@JSX])
  > EOF
  $ ./pp.exe -impl static.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let __melhole_static_1 =
    Melhole.View.static
      (Melhole.Template.html
         "<header class=\"top\"><h1>Hi &amp; &lt;bye&gt;</h1></header>")
  let __melhole_element_2 = React.of_child __melhole_static_1
  let header = __melhole_element_2

Holes at every depth; markers only between neighbours that would merge:

  $ cat > holes.ml <<'EOF'
  > let row ~name ~count ~extra =
  >   ((p ~children:[ React.string "a"; React.string name; React.string "b"; extra; extra;
  >                   ((b ~children:[ React.int count ] ()) [@JSX]) ] ()) [@JSX])
  > EOF
  $ ./pp.exe -impl holes.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  type ('melhole_0, 'melhole_1, 'melhole_2, 'melhole_3) __melhole_frame_1 =
    {
    __melhole_frame_1_hole_0: 'melhole_0 ;
    __melhole_frame_1_hole_1: 'melhole_1 ;
    __melhole_frame_1_hole_2: 'melhole_2 ;
    __melhole_frame_1_hole_3: 'melhole_3 ;
    mutable __melhole_frame_1_slot_0: Melhole.View.input ;
    mutable __melhole_frame_1_slot_1: Melhole.View.input ;
    mutable __melhole_frame_1_slot_2: Melhole.View.input }[@@ocaml.warning
                                                            "-34-69"]
  let __melhole_template_2 =
    Melhole.View.template
      (Melhole.Template.html "<p>a<!---->b<!----><b></b></p>")
      {
        Js.Fn.I1 =
          (fun __melhole_node ->
             let __melhole_node_0 = Melhole.Template.first __melhole_node in
             let __melhole_node_1 = Melhole.Template.next __melhole_node_0 in
             let __melhole_node_2 = Melhole.Template.next __melhole_node_1 in
             let __melhole_node_3 = Melhole.Template.next __melhole_node_2 in
             let __melhole_node_4 = Melhole.Template.next __melhole_node_3 in
             {
               __melhole_frame_1_hole_0 =
                 (Melhole.View.text_at
                    {
                      Melhole.Template.parent = __melhole_node;
                      before = (Melhole.Template.next_or_end __melhole_node_0)
                    });
               __melhole_frame_1_hole_1 =
                 (Melhole.View.content_hole
                    {
                      Melhole.Template.parent = __melhole_node;
                      before = (Melhole.Template.next_or_end __melhole_node_2)
                    });
               __melhole_frame_1_hole_2 =
                 (Melhole.View.content_hole
                    {
                      Melhole.Template.parent = __melhole_node;
                      before = (Melhole.Template.next_or_end __melhole_node_3)
                    });
               __melhole_frame_1_hole_3 =
                 (Melhole.Template.element __melhole_node_4);
               __melhole_frame_1_slot_0 = Melhole.View.unset;
               __melhole_frame_1_slot_1 = Melhole.View.unset;
               __melhole_frame_1_slot_2 = Melhole.View.unset
             })
      }
      {
        Melhole.View.placed = None;
        released =
          (Some
             {
               Js.Fn.I1 =
                 (fun __melhole_frame ->
                    Melhole.View.release_content
                      __melhole_frame.__melhole_frame_1_hole_1;
                    Melhole.View.release_content
                      __melhole_frame.__melhole_frame_1_hole_2)
             });
        forgotten =
          (Some
             {
               Js.Fn.I1 =
                 (fun __melhole_frame ->
                    (__melhole_frame.__melhole_frame_1_slot_0 <-
                       (Melhole.View.Input Melhole.View.unset);
                     __melhole_frame.__melhole_frame_1_slot_1 <-
                       (Melhole.View.Input Melhole.View.unset));
                    __melhole_frame.__melhole_frame_1_slot_2 <-
                      (Melhole.View.Input Melhole.View.unset))
             })
      }
  let row ~name ~count ~extra =
    React.of_child
      (Melhole.View.compiled __melhole_template_2
         {
           Js.Fn.I1 =
             (fun __melhole_frame ->
                ((let __melhole_hole_0 =
                    __melhole_frame.__melhole_frame_1_hole_0 in
                  let __melhole_hole_1 =
                    __melhole_frame.__melhole_frame_1_hole_1 in
                  let __melhole_hole_2 =
                    __melhole_frame.__melhole_frame_1_hole_2 in
                  let __melhole_hole_3 =
                    __melhole_frame.__melhole_frame_1_hole_3 in
                  let __melhole_changed_0 =
                    Melhole.View.check __melhole_frame.__melhole_frame_1_slot_0
                      count in
                  __melhole_frame.__melhole_frame_1_slot_0 <-
                    (Melhole.View.Input count);
                  (let __melhole_changed_1 =
                     Melhole.View.check
                       __melhole_frame.__melhole_frame_1_slot_1 extra in
                   __melhole_frame.__melhole_frame_1_slot_1 <-
                     (Melhole.View.Input extra);
                   (let __melhole_changed_2 =
                      Melhole.View.check
                        __melhole_frame.__melhole_frame_1_slot_2 name in
                    __melhole_frame.__melhole_frame_1_slot_2 <-
                      (Melhole.View.Input name);
                    if __melhole_changed_2 == Melhole.View.Changed
                    then
                      Melhole.Dom_api.show __melhole_hole_0
                        (Melhole.Dom_api.shown_string (name : string));
                    if __melhole_changed_1 == Melhole.View.Changed
                    then
                      Melhole.View.set_content __melhole_hole_1
                        (React.to_child extra);
                    if __melhole_changed_1 == Melhole.View.Changed
                    then
                      Melhole.View.set_content __melhole_hole_2
                        (React.to_child extra);
                    if __melhole_changed_0 == Melhole.View.Changed
                    then
                      Melhole.View.write_sole_text __melhole_hole_3
                        (Melhole.Dom_api.shown_int count);
                    ())))
                [@ocaml.warning "-26-27"]))
         })

Every kind of prop, static and dynamic, required and optional:

  $ cat > props.ml <<'EOF'
  > let form ~text ~flag ~tab ~opacity ~style ~ref ~maybe ~html ~onInput =
  >   ((input ~className:text ~id:"name" ~disabled:flag ~required:true ~readOnly:false
  >      ~ariaHidden:flag ~tabIndex:tab ~maxLength:3 ~value:text ~checked:flag
  >      ~style ~ref ?title:maybe ~onChange:onInput ?onKeyDown:None ()) [@JSX]),
  >   ((div ~dangerouslySetInnerHTML:html ~strokeWidth:"2" ~htmlFor:"x" ()) [@JSX])
  > EOF
  $ ./pp.exe -impl props.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let __melhole_event_1 = Melhole.Events.delegate_tracked "onchange"
  let __melhole_event_2 = Melhole.Events.delegate "keydown"
  type ('melhole_0, 'melhole_1, 'melhole_2, 'melhole_3,
    'melhole_4) __melhole_frame_3 =
    {
    __melhole_frame_3_hole_0: 'melhole_0 ;
    __melhole_frame_3_hole_4: 'melhole_1 ;
    __melhole_frame_3_hole_5: 'melhole_2 ;
    __melhole_frame_3_hole_6: 'melhole_3 ;
    __melhole_frame_3_hole_7: 'melhole_4 ;
    mutable __melhole_frame_3_slot_0: Melhole.View.input ;
    mutable __melhole_frame_3_slot_1: Melhole.View.input ;
    mutable __melhole_frame_3_slot_2: Melhole.View.input ;
    mutable __melhole_frame_3_slot_3: Melhole.View.input ;
    mutable __melhole_frame_3_slot_4: Melhole.View.input ;
    mutable __melhole_frame_3_slot_5: Melhole.View.input ;
    mutable __melhole_frame_3_slot_6: Melhole.View.input ;
    mutable __melhole_frame_3_slot_7: Melhole.View.input ;
    mutable __melhole_frame_3_slot_8: Melhole.View.input }[@@ocaml.warning
                                                            "-34-69"]
  let __melhole_template_4 =
    Melhole.View.template
      (Melhole.Template.html "<input id=\"name\" required maxLength=\"3\">")
      {
        Js.Fn.I1 =
          (fun __melhole_node ->
             {
               __melhole_frame_3_hole_0 =
                 (Melhole.Template.element __melhole_node);
               __melhole_frame_3_hole_4 =
                 (Melhole.View.controlled_hole
                    (Melhole.Template.element __melhole_node) "value");
               __melhole_frame_3_hole_5 =
                 (Melhole.View.controlled_hole
                    (Melhole.Template.element __melhole_node) "checked");
               __melhole_frame_3_hole_6 =
                 (Melhole.View.style_hole
                    (Melhole.Template.element __melhole_node));
               __melhole_frame_3_hole_7 =
                 (Melhole.View.reference_hole
                    (Melhole.Template.element __melhole_node));
               __melhole_frame_3_slot_0 = Melhole.View.unset;
               __melhole_frame_3_slot_1 = Melhole.View.unset;
               __melhole_frame_3_slot_2 = Melhole.View.unset;
               __melhole_frame_3_slot_3 = Melhole.View.unset;
               __melhole_frame_3_slot_4 = Melhole.View.unset;
               __melhole_frame_3_slot_5 = Melhole.View.unset;
               __melhole_frame_3_slot_6 = Melhole.View.unset;
               __melhole_frame_3_slot_7 = Melhole.View.unset;
               __melhole_frame_3_slot_8 = Melhole.View.unset
             })
      }
      {
        Melhole.View.placed =
          (Some
             {
               Js.Fn.I1 =
                 (fun __melhole_frame ->
                    Melhole.View.place_reference
                      __melhole_frame.__melhole_frame_3_hole_7)
             });
        released =
          (Some
             {
               Js.Fn.I1 =
                 (fun __melhole_frame ->
                    Melhole.View.release_reference
                      __melhole_frame.__melhole_frame_3_hole_7)
             });
        forgotten =
          (Some
             {
               Js.Fn.I1 =
                 (fun __melhole_frame ->
                    (((((((__melhole_frame.__melhole_frame_3_slot_0 <-
                             (Melhole.View.Input Melhole.View.unset);
                           __melhole_frame.__melhole_frame_3_slot_1 <-
                             (Melhole.View.Input Melhole.View.unset));
                          __melhole_frame.__melhole_frame_3_slot_2 <-
                            (Melhole.View.Input Melhole.View.unset));
                         __melhole_frame.__melhole_frame_3_slot_3 <-
                           (Melhole.View.Input Melhole.View.unset));
                        __melhole_frame.__melhole_frame_3_slot_4 <-
                          (Melhole.View.Input Melhole.View.unset));
                       __melhole_frame.__melhole_frame_3_slot_5 <-
                         (Melhole.View.Input Melhole.View.unset));
                      __melhole_frame.__melhole_frame_3_slot_6 <-
                        (Melhole.View.Input Melhole.View.unset));
                     __melhole_frame.__melhole_frame_3_slot_7 <-
                       (Melhole.View.Input Melhole.View.unset));
                    __melhole_frame.__melhole_frame_3_slot_8 <-
                      (Melhole.View.Input Melhole.View.unset))
             })
      }
  type 'melhole_0 __melhole_frame_5 =
    {
    __melhole_frame_5_hole_0: 'melhole_0 ;
    mutable __melhole_frame_5_slot_0: Melhole.View.input }[@@ocaml.warning
                                                            "-34-69"]
  let __melhole_template_6 =
    Melhole.View.template
      (Melhole.Template.html "<div stroke-width=\"2\" for=\"x\"></div>")
      {
        Js.Fn.I1 =
          (fun __melhole_node ->
             {
               __melhole_frame_5_hole_0 =
                 (Melhole.View.prop_hole
                    (Melhole.Template.element __melhole_node) "innerHTML");
               __melhole_frame_5_slot_0 = Melhole.View.unset
             })
      }
      {
        Melhole.View.placed = None;
        released = None;
        forgotten =
          (Some
             {
               Js.Fn.I1 =
                 (fun __melhole_frame ->
                    __melhole_frame.__melhole_frame_5_slot_0 <-
                      (Melhole.View.Input Melhole.View.unset))
             })
      }
  let form ~text ~flag ~tab ~opacity ~style ~ref ~maybe ~html ~onInput =
    ((React.of_child
        (Melhole.View.compiled __melhole_template_4
           {
             Js.Fn.I1 =
               (fun __melhole_frame ->
                  ((let __melhole_hole_0 =
                      __melhole_frame.__melhole_frame_3_hole_0 in
                    let __melhole_hole_4 =
                      __melhole_frame.__melhole_frame_3_hole_4 in
                    let __melhole_hole_5 =
                      __melhole_frame.__melhole_frame_3_hole_5 in
                    let __melhole_hole_6 =
                      __melhole_frame.__melhole_frame_3_hole_6 in
                    let __melhole_hole_7 =
                      __melhole_frame.__melhole_frame_3_hole_7 in
                    let __melhole_hole_1 = __melhole_hole_0 in
                    let __melhole_hole_2 = __melhole_hole_0 in
                    let __melhole_hole_3 = __melhole_hole_0 in
                    let __melhole_hole_8 = __melhole_hole_0 in
                    let __melhole_hole_9 = __melhole_hole_0 in
                    let __melhole_hole_10 = __melhole_hole_0 in
                    let __melhole_key_9 = __melhole_event_1 in
                    let __melhole_key_10 = __melhole_event_2 in
                    let __melhole_changed_0 =
                      Melhole.View.check
                        __melhole_frame.__melhole_frame_3_slot_0 flag in
                    __melhole_frame.__melhole_frame_3_slot_0 <-
                      (Melhole.View.Input flag);
                    (let __melhole_changed_1 =
                       Melhole.View.check
                         __melhole_frame.__melhole_frame_3_slot_1 maybe in
                     __melhole_frame.__melhole_frame_3_slot_1 <-
                       (Melhole.View.Input maybe);
                     (let __melhole_changed_2 =
                        Melhole.View.check
                          __melhole_frame.__melhole_frame_3_slot_2 onInput in
                      __melhole_frame.__melhole_frame_3_slot_2 <-
                        (Melhole.View.Input onInput);
                      (let __melhole_changed_3 =
                         Melhole.View.check
                           __melhole_frame.__melhole_frame_3_slot_3 style in
                       __melhole_frame.__melhole_frame_3_slot_3 <-
                         (Melhole.View.Input style);
                       (let __melhole_changed_4 =
                          Melhole.View.check
                            __melhole_frame.__melhole_frame_3_slot_4 tab in
                        __melhole_frame.__melhole_frame_3_slot_4 <-
                          (Melhole.View.Input tab);
                        (let __melhole_changed_5 =
                           Melhole.View.check
                             __melhole_frame.__melhole_frame_3_slot_5 text in
                         __melhole_frame.__melhole_frame_3_slot_5 <-
                           (Melhole.View.Input text);
                         (let __melhole_changed_6 =
                            Melhole.View.check
                              __melhole_frame.__melhole_frame_3_slot_6 () in
                          __melhole_frame.__melhole_frame_3_slot_6 <-
                            (Melhole.View.Input ());
                          if __melhole_changed_5 == Melhole.View.Changed
                          then
                            Melhole.View.write_attr __melhole_hole_0 "class"
                              (Some (text : string));
                          if __melhole_changed_0 == Melhole.View.Changed
                          then
                            (let __melhole_value =
                               if (flag : bool) then Some "" else None in
                             Melhole.View.put_attr
                               __melhole_frame.__melhole_frame_3_slot_7
                               __melhole_hole_1 "disabled" __melhole_value;
                             __melhole_frame.__melhole_frame_3_slot_7 <-
                               (Melhole.View.Input __melhole_value));
                          if __melhole_changed_0 == Melhole.View.Changed
                          then
                            (let __melhole_value =
                               Some (if (flag : bool) then "true" else "false") in
                             Melhole.View.put_attr
                               __melhole_frame.__melhole_frame_3_slot_8
                               __melhole_hole_2 "aria-hidden" __melhole_value;
                             __melhole_frame.__melhole_frame_3_slot_8 <-
                               (Melhole.View.Input __melhole_value));
                          if __melhole_changed_4 == Melhole.View.Changed
                          then
                            Melhole.View.write_attr __melhole_hole_3 "tabIndex"
                              (Some (string_of_int (tab : int)));
                          if __melhole_changed_5 == Melhole.View.Changed
                          then
                            Melhole.View.set_prop __melhole_hole_4
                              (text : string);
                          if __melhole_changed_0 == Melhole.View.Changed
                          then
                            Melhole.View.set_prop __melhole_hole_5
                              (flag : bool);
                          if __melhole_changed_3 == Melhole.View.Changed
                          then
                            Melhole.View.set_style __melhole_hole_6
                              (ReactDOM.Style.declarations style);
                          Melhole.View.set_reference __melhole_hole_7
                            (ReactDOM.Ref.identity ref)
                            (ReactDOM.Ref.attach ref);
                          if __melhole_changed_1 == Melhole.View.Changed
                          then
                            Melhole.View.write_attr __melhole_hole_8 "title"
                              (maybe : string option);
                          if __melhole_changed_2 == Melhole.View.Changed
                          then
                            Melhole.View.put_handler __melhole_hole_9
                              __melhole_key_9
                              (fun __melhole_event ->
                                 onInput (React.Event.ofNative __melhole_event));
                          if __melhole_changed_6 == Melhole.View.Changed
                          then
                            Melhole.View.put_handler __melhole_hole_10
                              __melhole_key_10
                              (fun __melhole_event ->
                                 Stdlib.Option.iter
                                   (fun handle ->
                                      handle
                                        (React.Event.ofNative __melhole_event))
                                   None);
                          ())))))))
                  [@ocaml.warning "-26-27"]))
           })),
      (React.of_child
         (Melhole.View.compiled __melhole_template_6
            {
              Js.Fn.I1 =
                (fun __melhole_frame ->
                   ((let __melhole_hole_0 =
                       __melhole_frame.__melhole_frame_5_hole_0 in
                     let __melhole_changed_0 =
                       Melhole.View.check
                         __melhole_frame.__melhole_frame_5_slot_0 html in
                     __melhole_frame.__melhole_frame_5_slot_0 <-
                       (Melhole.View.Input html);
                     if __melhole_changed_0 == Melhole.View.Changed
                     then
                       Melhole.View.set_prop __melhole_hole_0
                         (Melhole.View.html_of html);
                     ())
                   [@ocaml.warning "-26-27"]))
            })))

A component with optional, defaulted and children props, and its signature:

  $ cat > card.ml <<'EOF'
  > let make ~title ?(size = 1) ?subtitle ~children () =
  >   ((section ~children:[ React.string title; children ] ()) [@JSX])
  > [@@react.component]
  > let nothing = fun () -> React.null [@@react.component]
  > EOF
  $ ./pp.exe -impl card.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let __melhole_component_1 = Melact_runtime.Component.pure ~name:"Card.make"
  include
    struct
      type ('melhole_0, 'melhole_1) __melhole_frame_2 =
        {
        __melhole_frame_2_hole_0: 'melhole_0 ;
        __melhole_frame_2_hole_1: 'melhole_1 ;
        mutable __melhole_frame_2_slot_0: Melhole.View.input ;
        mutable __melhole_frame_2_slot_1: Melhole.View.input }[@@ocaml.warning
                                                                "-34-69"]
      let __melhole_template_3 =
        Melhole.View.template
          (Melhole.Template.html "<section><!----></section>")
          {
            Js.Fn.I1 =
              (fun __melhole_node ->
                 let __melhole_node_0 = Melhole.Template.first __melhole_node in
                 {
                   __melhole_frame_2_hole_0 =
                     (Melhole.View.text_at
                        {
                          Melhole.Template.parent = __melhole_node;
                          before =
                            (Melhole.Template.first_or_end __melhole_node)
                        });
                   __melhole_frame_2_hole_1 =
                     (Melhole.View.content_hole
                        {
                          Melhole.Template.parent = __melhole_node;
                          before =
                            (Melhole.Template.next_or_end __melhole_node_0)
                        });
                   __melhole_frame_2_slot_0 = Melhole.View.unset;
                   __melhole_frame_2_slot_1 = Melhole.View.unset
                 })
          }
          {
            Melhole.View.placed = None;
            released =
              (Some
                 {
                   Js.Fn.I1 =
                     (fun __melhole_frame ->
                        Melhole.View.release_content
                          __melhole_frame.__melhole_frame_2_hole_1)
                 });
            forgotten =
              (Some
                 {
                   Js.Fn.I1 =
                     (fun __melhole_frame ->
                        __melhole_frame.__melhole_frame_2_slot_0 <-
                          (Melhole.View.Input Melhole.View.unset);
                        __melhole_frame.__melhole_frame_2_slot_1 <-
                          (Melhole.View.Input Melhole.View.unset))
                 })
          }
      let makeProps =
        ((fun ~title:(title as __melhole_prop_0) ?size:__melhole_prop_1_given
            ?subtitle:(subtitle as __melhole_prop_2)
            ~children:(children as __melhole_prop_3) ?key:__melhole_key () ->
            let size as __melhole_prop_1 =
              match __melhole_prop_1_given with
              | Some __melhole_value when
                  not (Js.Undefined.testAny __melhole_value) -> __melhole_value
              | Some _ | None -> 1 in
            let __melhole_element =
              React.of_child
                (Melhole.View.pure __melhole_component_1
                   [|(Melhole.View.Input __melhole_prop_0);(Melhole.View.Input
                                                              __melhole_prop_1);(
                     Melhole.View.Input __melhole_prop_3)|]
                   (fun () ->
                      React.to_child
                        (React.of_child
                           (Melhole.View.compiled __melhole_template_3
                              {
                                Js.Fn.I1 =
                                  (fun __melhole_frame ->
                                     ((let __melhole_hole_0 =
                                         __melhole_frame.__melhole_frame_2_hole_0 in
                                       let __melhole_hole_1 =
                                         __melhole_frame.__melhole_frame_2_hole_1 in
                                       let __melhole_changed_0 =
                                         Melhole.View.check
                                           __melhole_frame.__melhole_frame_2_slot_0
                                           children in
                                       __melhole_frame.__melhole_frame_2_slot_0
                                         <- (Melhole.View.Input children);
                                       (let __melhole_changed_1 =
                                          Melhole.View.check
                                            __melhole_frame.__melhole_frame_2_slot_1
                                            title in
                                        __melhole_frame.__melhole_frame_2_slot_1
                                          <- (Melhole.View.Input title);
                                        if
                                          __melhole_changed_1 ==
                                            Melhole.View.Changed
                                        then
                                          Melhole.Dom_api.show __melhole_hole_0
                                            (Melhole.Dom_api.shown_string
                                               (title : string));
                                        if
                                          __melhole_changed_0 ==
                                            Melhole.View.Changed
                                        then
                                          Melhole.View.set_content
                                            __melhole_hole_1
                                            (React.to_child children);
                                        ()))
                                     [@ocaml.warning "-26-27"]))
                              })))) in
            (React.Props
               (match __melhole_key with
                | None -> __melhole_element
                | Some key ->
                    React.of_child
                      (Melhole.View.with_key key
                         (React.to_child __melhole_element))) : <
                                                                  title: unit  ;
                                                                  size: 
                                                                    unit option 
                                                                    ;subtitle: 
                                                                      unit
                                                                      option  ;
                                                                  children: 
                                                                    unit   > 
                                                                  React.props))
        [@warning "-16"])
      external make :
        <
          title: unit  ;size: unit option  ;subtitle: unit option  ;children: 
                                                                      unit   > 
          React.props -> React.element = "%identity"
    end
  let __melhole_component_4 =
    Melact_runtime.Component.pure ~name:"Card.nothing"
  include
    struct
      let nothingProps =
        ((fun ?key:__melhole_key () ->
            let __melhole_element =
              React.of_child
                (Melhole.View.pure __melhole_component_4 [||]
                   (fun () -> React.to_child React.null)) in
            (React.Props
               (match __melhole_key with
                | None -> __melhole_element
                | Some key ->
                    React.of_child
                      (Melhole.View.with_key key
                         (React.to_child __melhole_element))) : <  > 
                                                                  React.props))
        [@warning "-16"])
      external nothing : <  >  React.props -> React.element = "%identity"
    end
  $ cat > card.mli <<'EOF'
  > val make : title:string -> ?size:int -> ?subtitle:string -> children:React.element -> React.element
  > [@@react.component]
  > EOF
  $ ./pp.exe -intf card.mli
  val makeProps :
    title:string ->
      ?size:int ->
        ?subtitle:string ->
          children:React.element ->
            ?key:string ->
              unit ->
                <
                  title: unit  ;size: unit option  ;subtitle: unit option  ;
                  children: unit   >  React.props
  val make :
    < title: unit  ;size: unit option  ;subtitle: unit option  ;children: unit  
      >  React.props -> React.element

React.forwardRef: the ref becomes an optional prop and reaches the body as reason-react passes it:

  $ cat > fancy.ml <<'EOF'
  > let make = React.forwardRef (fun ~label ref ->
  >   ((input ~placeholder:label ?ref:(Option.map ReactDOM.Ref.domRef (Js.Nullable.toOption ref)) ()) [@JSX]))
  > [@@react.component]
  > EOF
  $ ./pp.exe -impl fancy.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let __melhole_component_1 = Melact_runtime.Component.pure ~name:"Fancy.make"
  include
    struct
      type ('melhole_0, 'melhole_1) __melhole_frame_2 =
        {
        __melhole_frame_2_hole_0: 'melhole_0 ;
        __melhole_frame_2_hole_1: 'melhole_1 ;
        mutable __melhole_frame_2_slot_0: Melhole.View.input }[@@ocaml.warning
                                                                "-34-69"]
      let __melhole_template_3 =
        Melhole.View.template (Melhole.Template.html "<input>")
          {
            Js.Fn.I1 =
              (fun __melhole_node ->
                 {
                   __melhole_frame_2_hole_0 =
                     (Melhole.Template.element __melhole_node);
                   __melhole_frame_2_hole_1 =
                     (Melhole.View.reference_hole
                        (Melhole.Template.element __melhole_node));
                   __melhole_frame_2_slot_0 = Melhole.View.unset
                 })
          }
          {
            Melhole.View.placed =
              (Some
                 {
                   Js.Fn.I1 =
                     (fun __melhole_frame ->
                        Melhole.View.place_reference
                          __melhole_frame.__melhole_frame_2_hole_1)
                 });
            released =
              (Some
                 {
                   Js.Fn.I1 =
                     (fun __melhole_frame ->
                        Melhole.View.release_reference
                          __melhole_frame.__melhole_frame_2_hole_1)
                 });
            forgotten =
              (Some
                 {
                   Js.Fn.I1 =
                     (fun __melhole_frame ->
                        __melhole_frame.__melhole_frame_2_slot_0 <-
                          (Melhole.View.Input Melhole.View.unset))
                 })
          }
      let makeProps =
        ((fun ~label:(label as __melhole_prop_0)
            ?ref:(__melhole_forwarded_ref as __melhole_prop_1)
            ?key:__melhole_key () ->
            let __melhole_element =
              React.of_child
                (Melhole.View.pure __melhole_component_1
                   [|(Melhole.View.Input __melhole_prop_0);(Melhole.View.Input
                                                              __melhole_prop_1)|]
                   (fun () ->
                      React.to_child
                        (let ref =
                           ReactDOM.Ref.forwarded __melhole_forwarded_ref in
                         React.of_child
                           (Melhole.View.compiled __melhole_template_3
                              {
                                Js.Fn.I1 =
                                  (fun __melhole_frame ->
                                     ((let __melhole_hole_0 =
                                         __melhole_frame.__melhole_frame_2_hole_0 in
                                       let __melhole_hole_1 =
                                         __melhole_frame.__melhole_frame_2_hole_1 in
                                       let __melhole_changed_0 =
                                         Melhole.View.check
                                           __melhole_frame.__melhole_frame_2_slot_0
                                           label in
                                       __melhole_frame.__melhole_frame_2_slot_0
                                         <- (Melhole.View.Input label);
                                       if
                                         __melhole_changed_0 ==
                                           Melhole.View.Changed
                                       then
                                         Melhole.View.write_attr
                                           __melhole_hole_0 "placeholder"
                                           (Some (label : string));
                                       Melhole.View.set_reference
                                         __melhole_hole_1
                                         (Stdlib.Option.fold
                                            ~none:ReactDOM.Ref.absent
                                            ~some:ReactDOM.Ref.identity
                                            (Option.map ReactDOM.Ref.domRef
                                               (Js.Nullable.toOption ref)))
                                         (Stdlib.Option.fold ~none:ignore
                                            ~some:ReactDOM.Ref.attach
                                            (Option.map ReactDOM.Ref.domRef
                                               (Js.Nullable.toOption ref)));
                                       ())
                                     [@ocaml.warning "-26-27"]))
                              })))) in
            (React.Props
               (match __melhole_key with
                | None -> __melhole_element
                | Some key ->
                    React.of_child
                      (Melhole.View.with_key key
                         (React.to_child __melhole_element))) : < label: unit  
                                                                  > 
                                                                  React.props))
        [@warning "-16"])
      external make :
        < label: unit   >  React.props -> React.element = "%identity"
    end

Calls with children, keys and fragments:

  $ cat > calls.ml <<'EOF'
  > let one = ((Card.createElement ~title:"a" ~children:[ React.string "x" ] ()) [@JSX])
  > let many = ((Card.createElement ~title:"a" ~key:"k" ~children:[ React.string "x"; React.string "y" ] ()) [@JSX])
  > let none = ((Card.make ~title:"a" ~children:[] ()) [@JSX])
  > let rows items = React.array (Array.map (fun item -> ((li ~key:item ~children:[ React.string item ] ()) [@JSX])) items)
  > let both = (([ one; many ]) [@JSX])
  > EOF
  $ ./pp.exe -impl calls.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let one =
    Card.make (Card.makeProps ~title:"a" ~children:(React.string "x") ())
  let many =
    React.keyed ("k" : string)
      (Card.make
         (Card.makeProps ~title:"a"
            ~children:(React.array [|(React.string "x");(React.string "y")|])
            ()))
  let none = Card.make (Card.makeProps ~title:"a" ())
  type 'melhole_0 __melhole_frame_1 =
    {
    __melhole_frame_1_hole_0: 'melhole_0 ;
    mutable __melhole_frame_1_slot_0: Melhole.View.input }[@@ocaml.warning
                                                            "-34-69"]
  let __melhole_template_2 =
    Melhole.View.template (Melhole.Template.html "<li></li>")
      {
        Js.Fn.I1 =
          (fun __melhole_node ->
             {
               __melhole_frame_1_hole_0 =
                 (Melhole.Template.element __melhole_node);
               __melhole_frame_1_slot_0 = Melhole.View.unset
             })
      }
      {
        Melhole.View.placed = None;
        released = None;
        forgotten =
          (Some
             {
               Js.Fn.I1 =
                 (fun __melhole_frame ->
                    __melhole_frame.__melhole_frame_1_slot_0 <-
                      (Melhole.View.Input Melhole.View.unset))
             })
      }
  let rows items =
    React.array
      (Array.map
         (fun item ->
            React.of_child
              (Melhole.View.with_key (item : string)
                 (React.to_child
                    (React.of_child
                       (Melhole.View.compiled __melhole_template_2
                          {
                            Js.Fn.I1 =
                              (fun __melhole_frame ->
                                 ((let __melhole_hole_0 =
                                     __melhole_frame.__melhole_frame_1_hole_0 in
                                   let __melhole_changed_0 =
                                     Melhole.View.check
                                       __melhole_frame.__melhole_frame_1_slot_0
                                       item in
                                   __melhole_frame.__melhole_frame_1_slot_0 <-
                                     (Melhole.View.Input item);
                                   if
                                     __melhole_changed_0 ==
                                       Melhole.View.Changed
                                   then
                                     Melhole.View.write_sole_text
                                       __melhole_hole_0
                                       (Melhole.Dom_api.shown_string
                                          (item : string));
                                   ())
                                 [@ocaml.warning "-26-27"]))
                          }))))) items)
  let both =
    React.of_child
      (Melhole.View.list [React.to_child one; React.to_child many])

Hooks get one key per call site, also inside custom hooks:

  $ cat > hooks.ml <<'EOF'
  > let useToggle () = React.useState (fun () -> false)
  > let make () =
  >   let shown, _ = useToggle () in
  >   React.useEffect1 (fun () -> None) [| shown |];
  >   React.string (React.useContext Theme.context)
  > [@@react.component]
  > EOF
  $ ./pp.exe -impl hooks.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let __melhole_hook_1 =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let ((useToggle)[@melhole.hook (4, 1, [], [], `Unread)]) =
    fun () ->
      (React.useState (Melact_runtime.Hook.unchecked __melhole_hook_1))
        (fun () -> false)
  let __melhole_component_2 = Melact_runtime.Component.pure ~name:"Hooks.make"
  include
    struct
      let __melhole_hook_3 =
        (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
      let makeProps =
        ((fun ?key:__melhole_key () ->
            let __melhole_element =
              React.of_child
                (Melact_runtime.Instance.component __melhole_component_2 
                   [||]
                   (fun () ->
                      React.to_child
                        (let (shown, _) = useToggle () in
                         (React.useEffect1
                            (Melact_runtime.Hook.unchecked __melhole_hook_3))
                           ((fun () -> None)[@alert "+hook"]) [|shown|];
                         React.string (React.useContext Theme.context)))) in
            (React.Props
               (match __melhole_key with
                | None -> __melhole_element
                | Some key ->
                    React.of_child
                      (Melhole.View.with_key key
                         (React.to_child __melhole_element))) : <  > 
                                                                  React.props))
        [@warning "-16"])
      external make : <  >  React.props -> React.element = "%identity"
    end

The hook alert, off in the file, is back on in the callbacks and branches of a component body. An
expression or a let carrying react-rules-of-hooks-ppx's [@disable_order_of_hooks] turns it off again
for what it holds, and keeps the attribute; on the component, nothing turns it back on. The order
below is the refs in a callback, the opted-out call in one, the opted-out conditional, the opted-out
let, then the opted-out component:

  $ cat > order.ml <<'EOF'
  > let make ~flag =
  >   let refs = List.map (fun _ -> React.useRef 0) [ 1; 2 ] in
  >   let opted = List.map (fun _ -> (React.useRef 0 [@disable_order_of_hooks])) [ 1; 2 ] in
  >   let around = (if flag then React.useRef 1 else React.useRef 2) [@disable_order_of_hooks] in
  >   let bound = List.map (fun _ -> React.useRef 0) [ 1; 2 ] [@@disable_order_of_hooks] in
  >   ignore (refs, opted, around, bound);
  >   React.null
  > [@@react.component]
  > let whole ~flag = (if flag then React.useRef 1 else React.useRef 2).current [@@react.component] [@@disable_order_of_hooks]
  > EOF
  $ ./pp.exe -impl order.ml | grep -o '\[@alert "[+-]hook"\]\|disable_order_of_hooks'
  [@alert "+hook"]
  [@alert "-hook"]
  disable_order_of_hooks
  [@alert "+hook"]
  [@alert "-hook"]
  disable_order_of_hooks
  [@alert "-hook"]
  disable_order_of_hooks
  disable_order_of_hooks

With -hook-order unchecked the alert stays off in the whole file, for a project that calls hooks
there knowingly; -alert -hook given to the compiler cannot do it, since the file turns the alert
back on itself:

  $ ./pp.exe -hook-order unchecked -impl order.ml | grep -o '\[@alert "[+-]hook"\]\|disable_order_of_hooks'
  disable_order_of_hooks
  disable_order_of_hooks
  disable_order_of_hooks
  disable_order_of_hooks

reason-react's uncurried hooks get keys as the others do, and a hook fact also under a local open, which is
pushed down to where React's names are read; it stays where it is when a binding under it names one of them:

  $ cat > uncurried.ml <<'EOF'
  > let useCount () = React.Uncurried.useState (fun () -> 0)
  > let useTotal () = React.(Uncurried.useReducer (fun total by -> total + by) 0)
  > let useLabel () = React.(let label, _ = useState (fun () -> string "label") in label)
  > let useShadowed () = React.(let string = useState (fun () -> 0) in string)
  > EOF
  $ ./pp.exe -impl uncurried.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let __melhole_hook_1 =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let ((useCount)[@melhole.hook (4, 1, [], [], `Unread)]) =
    fun () ->
      (React.Uncurried.useState
         (Melact_runtime.Hook.unchecked __melhole_hook_1)) (fun () -> 0)
  let __melhole_hook_2 =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let ((useTotal)[@melhole.hook (4, 1, [], [], `Unread)]) =
    fun () ->
      (React.Uncurried.useReducer
         (Melact_runtime.Hook.unchecked __melhole_hook_2))
        (fun total by -> total + by) 0
  let __melhole_hook_3 =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let ((useLabel)[@melhole.hook (4, 1, [], [], `Unread)]) =
    fun () ->
      let (label, _) =
        (React.useState (Melact_runtime.Hook.unchecked __melhole_hook_3))
          (let open React in fun () -> string "label") in
      label
  let __melhole_hook_4_Uncurried =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let useShadowed () =
    let open React in
      let string =
        (useState (Melact_runtime.Hook.unchecked __melhole_hook_4_Uncurried))
          (fun () -> 0) in
      string

Under a file-wide open React a bare hook is React's, unless a local binding of the same name hides it:

  $ cat > opened.ml <<'EOF'
  > open React
  > let useCount () = useState (fun () -> 0)
  > let useHidden useState = useState (fun () -> 0)
  > EOF
  $ ./pp.exe -impl opened.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  open React
  let __melhole_hook_1 =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let ((useCount)[@melhole.hook (4, 1, [], [], `Unread)]) =
    fun () ->
      (React.useState (Melact_runtime.Hook.unchecked __melhole_hook_1))
        (fun () -> 0)
  let useHidden useState = useState (fun () -> 0)

With -melact-explain, melact-ppx tells what each component and custom hook compiles to, and why, at the place
that decides it:

  $ cat > explain.ml <<'EOF'
  > let useCount () = React.useState (fun () -> 0)
  > let useHidden () = ignore (React.useState (fun () -> 0)); 0
  > let[@react.component] counter () =
  >   let count, setCount = useCount () in
  >   (button ~onClick:(fun _ -> setCount (fun n -> n + 1)) ~children:[ React.int count ] () [@JSX])
  > let[@react.component] clock () =
  >   let count, _ = React.useState (fun () -> 0) in
  >   (span ~children:[ React.float (Js.Date.now ()) ; React.int count ] () [@JSX])
  > let[@react.component] hidden () = (span ~children:[ React.int (useHidden ()) ] () [@JSX])
  > let[@react.component] getter () = (span ~children:[ React.string (Settings.current ()) ] () [@JSX])
  > let[@react.component] measured () =
  >   let box = React.useRef Js.Nullable.null in
  >   (div ~ref:(ReactDOM.Ref.domRef box) ~title:(string_of_int (Obj.magic box.current)) ~children:[] () [@JSX])
  > let[@react.component] inline () = (span ~children:[ React.int (fst (React.useState (fun () -> 0))) ] () [@JSX])
  > EOF
  $ ./pp.exe -melact-explain -impl explain.ml > /dev/null
  File "explain.ml", line 1, characters 4-12:
  melact: useCount has a hook fact: 1 hook slot
  File "explain.ml", line 2, characters 26-56:
  melact: useHidden has no hook fact, so a component that calls it is Component.make: calls React.useState inside an expression, or a hook the fact cannot count; a custom hook gets a fact when it calls React's hooks, custom hooks with facts and its hook parameters as the value of a let or a statement at the top of its body
  File "explain.ml", line 3, characters 0-170:
  melact: Explain.counter is Component.pure: its render reads only props, state, context and hooks
  File "explain.ml", line 3, characters 0-170:
  melact: Explain.counter has an update graph of 1 step: a change runs only the steps it reaches
  File "explain.ml", line 8, characters 32-48:
  melact: Explain.clock is Component.make and renders whole on every update: calls Js.Date.now with (), read as a getter of the world
  File "explain.ml", line 9, characters 62-76:
  melact: Explain.hidden is Component.make and renders whole on every update: calls useHidden, a hook without a fact: a custom hook gets one when its body calls its hooks at its top level and writes nothing of the world, and another module's only under -typed
  File "explain.ml", line 10, characters 65-86:
  melact: Explain.getter is Component.make and renders whole on every update: calls Settings.current with (), read as a getter of the world
  File "explain.ml", line 13, characters 71-82:
  melact: Explain.measured is Component.make, scheduled with the components that read the page: reads box.current, the page or what an effect left there
  File "explain.ml", line 11, characters 0-189:
  melact: Explain.measured has an update graph of 1 step: a change runs only the steps it reaches
  File "explain.ml", line 14, characters 0-111:
  melact: Explain.inline is Component.pure: its render reads only props, state, context and hooks
  File "explain.ml", line 14, characters 68-82:
  melact: Explain.inline has no update graph, so every step of its render runs on every update: uses React.useState inside an expression; the update graph reads hooks only as the value of a let or a statement at the top of the body

A function that calls a hook is a hook: named without use, it is an error at its first hook call, at the top level
and in a module, also when use is followed by a lower-case letter; a component, a hook, a plain function and a
value named with a leading underscore, which nothing calls, compile:

  $ cat > whenchanged.ml <<'EOF'
  > let whenChanged value = let previous = React.useRef value in ignore previous
  > EOF
  $ ./pp.exe -impl whenchanged.ml
  File "whenchanged.ml", line 1, characters 39-57:
  1 | let whenChanged value = let previous = React.useRef value in ignore previous
                                             ^^^^^^^^^^^^^^^^^^
  Error: melact: whenChanged calls the hook React.useRef, so it is a hook itself and must run on every render; React's rules and melact both need its name to start with use (rename it useWhenChanged), or a call of it is cached like a plain function's and its hooks get out of order; under staged_pps with -typed, melact-ppx gives it a hook fact whatever its name
  [1]

  $ cat > nested.ml <<'EOF'
  > module Inner = struct let pick ~useMemo value = useMemo (fun () -> value) [| value |] end
  > EOF
  $ ./pp.exe -impl nested.ml
  File "nested.ml", line 1, characters 48-85:
  1 | module Inner = struct let pick ~useMemo value = useMemo (fun () -> value) [| value |] end
                                                      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
  Error: melact: pick calls the hook useMemo, so it is a hook itself and must run on every render; React's rules and melact both need its name to start with use (rename it usePick), or a call of it is cached like a plain function's and its hooks get out of order; under staged_pps with -typed, melact-ppx gives it a hook fact whatever its name
  [1]

  $ cat > userName.ml <<'EOF'
  > let userName context = React.useContext context
  > EOF
  $ ./pp.exe -impl userName.ml
  File "userName.ml", line 1, characters 23-47:
  1 | let userName context = React.useContext context
                             ^^^^^^^^^^^^^^^^^^^^^^^^
  Error: melact: userName calls the hook React.useContext, so it is a hook itself and must run on every render; React's rules and melact both need its name to start with use (rename it useUserName), or a call of it is cached like a plain function's and its hooks get out of order; under staged_pps with -typed, melact-ppx gives it a hook fact whatever its name
  [1]

  $ cat > allowed.ml <<'EOF'
  > let useWhenChanged value = let previous = React.useRef value in ignore previous
  > let make () = let previous = React.useRef 0 in ignore previous; React.null
  > let plain value = value + 1
  > let _unused value = React.useRef value
  > EOF
  $ ./pp.exe -impl allowed.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let __melhole_hook_1 =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let ((useWhenChanged)[@melhole.hook (4, 1, [], [], `Unread)]) =
    fun value ->
      let previous =
        (React.useRef (Melact_runtime.Hook.unchecked __melhole_hook_1)) value in
      ignore previous
  let __melhole_hook_2 =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let make () =
    let previous =
      (React.useRef (Melact_runtime.Hook.unchecked __melhole_hook_2)) 0 in
    ignore previous; React.null
  let plain value = value + 1
  let __melhole_hook_3 =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let _unused value =
    (React.useRef (Melact_runtime.Hook.unchecked __melhole_hook_3)) value

Under -typed, a function that calls a hook gets a hook fact whatever its name, so a chain of them needs no
rename, also through a module of the same file; the component that calls the last one is pure and has an update
graph. One whose hooks cannot be counted is marked so in its .cmi, and a component that calls it renders whole:

  $ cat > chain.ml <<'EOF'
  > let leaf value = let shown, _ = React.useState (fun () -> value) in shown
  > let middle value = leaf value
  > let outer value = middle value
  > module Inner = struct let deep value = outer value end
  > let[@react.component] make ~value = let shown = Inner.deep value in (p ~children:[ React.string shown ] () [@JSX])
  > EOF
  $ ./pp.exe -typed -melact-explain -impl chain.ml > /dev/null
  File "chain.ml", line 1, characters 4-8:
  melact: leaf has a hook fact: 1 hook slot
  File "chain.ml", line 2, characters 4-10:
  melact: middle has a hook fact: 1 hook slot
  File "chain.ml", line 3, characters 4-9:
  melact: outer has a hook fact: 1 hook slot
  File "chain.ml", line 4, characters 26-30:
  melact: deep has a hook fact: 1 hook slot
  File "chain.ml", line 5, characters 0-114:
  melact: Chain.make is Component.pure: its render reads only props, state, context and hooks
  File "chain.ml", line 5, characters 0-114:
  melact: Chain.make has an update graph of 1 step: a change runs only the steps it reaches

  $ cat > branch.ml <<'EOF'
  > let pick flag value = if flag then fst (React.useState (fun () -> value)) else value
  > EOF
  $ ./pp.exe -typed -impl branch.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let __melhole_hook_1 =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let ((pick)[@melhole.hook_uncounted ]) =
    fun flag value ->
      if flag
      then
        fst
          ((React.useState (Melact_runtime.Hook.unchecked __melhole_hook_1))
             (fun () -> value))
      else value

Reason input:

  $ cat > greeting.re <<'EOF'
  > [@react.component]
  > let make = (~name) => <span className="greeting"> {React.string("Hello, " ++ name)} </span>;
  > EOF
  $ refmt --print ml greeting.re > greeting.ml
  $ ./pp.exe -impl greeting.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let __melhole_component_1 =
    Melact_runtime.Component.pure ~name:"Greeting.make"
  include
    struct
      type 'melhole_0 __melhole_frame_2 =
        {
        __melhole_frame_2_hole_0: 'melhole_0 ;
        mutable __melhole_frame_2_slot_0: Melhole.View.input ;
        mutable __melhole_frame_2_slot_1: Melhole.View.input }[@@ocaml.warning
                                                                "-34-69"]
      let __melhole_template_3 =
        Melhole.View.template
          (Melhole.Template.html "<span class=\"greeting\"></span>")
          {
            Js.Fn.I1 =
              (fun __melhole_node ->
                 {
                   __melhole_frame_2_hole_0 =
                     (Melhole.Template.element __melhole_node);
                   __melhole_frame_2_slot_0 = Melhole.View.unset;
                   __melhole_frame_2_slot_1 = Melhole.View.unset
                 })
          }
          {
            Melhole.View.placed = None;
            released = None;
            forgotten =
              (Some
                 {
                   Js.Fn.I1 =
                     (fun __melhole_frame ->
                        __melhole_frame.__melhole_frame_2_slot_0 <-
                          (Melhole.View.Input Melhole.View.unset);
                        __melhole_frame.__melhole_frame_2_slot_1 <-
                          (Melhole.View.Input Melhole.View.unset))
                 })
          }
      let makeProps =
        ((fun ~name:(name as __melhole_prop_0) ?key:__melhole_key () ->
            let __melhole_element =
              React.of_child
                (Melhole.View.pure __melhole_component_1
                   [|(Melhole.View.Input __melhole_prop_0)|]
                   (fun () ->
                      React.to_child
                        (React.of_child
                           (Melhole.View.compiled __melhole_template_3
                              {
                                Js.Fn.I1 =
                                  (fun __melhole_frame ->
                                     ((let __melhole_hole_0 =
                                         __melhole_frame.__melhole_frame_2_hole_0 in
                                       let __melhole_changed_0 =
                                         Melhole.View.check
                                           __melhole_frame.__melhole_frame_2_slot_0
                                           name in
                                       __melhole_frame.__melhole_frame_2_slot_0
                                         <- (Melhole.View.Input name);
                                       if
                                         __melhole_changed_0 ==
                                           Melhole.View.Changed
                                       then
                                         (let __melhole_value =
                                            ("Hello, " ^ name : string) in
                                          Melhole.View.put_sole_text
                                            __melhole_frame.__melhole_frame_2_slot_1
                                            __melhole_hole_0
                                            (Melhole.Dom_api.shown_string
                                               __melhole_value);
                                          __melhole_frame.__melhole_frame_2_slot_1
                                            <-
                                            (Melhole.View.Input __melhole_value));
                                       ())
                                     [@ocaml.warning "-26-27"]))
                              })))) in
            (React.Props
               (match __melhole_key with
                | None -> __melhole_element
                | Some key ->
                    React.of_child
                      (Melhole.View.with_key key
                         (React.to_child __melhole_element))) : < name: unit  
                                                                  > 
                                                                  React.props))
        [@warning "-16"])
      external make :
        < name: unit   >  React.props -> React.element = "%identity"[@@melhole.inline
                                                                      (2,
                                                                      (fun
                                                                      ~name ()
                                                                      ->
                                                                      ((span
                                                                      ~className:"greeting"
                                                                      ~children:
                                                                      [
                                                                      React.string
                                                                      ("Hello, "
                                                                      ^ name)]
                                                                      ())
                                                                      [@JSX ])))]
    end

mlx input:

  $ cat > greeting.mlx <<'EOF'
  > let[@react.component] make ~name =
  >   <span className="greeting">(React.string ("Hello, " ^ name))</span>
  > EOF
  $ mlx-pp greeting.mlx > greeting.ast
  $ ./pp.exe -impl greeting.ast
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let __melhole_component_1 =
    Melact_runtime.Component.pure ~name:"Greeting.make"
  include
    struct
      type 'melhole_0 __melhole_frame_2 =
        {
        __melhole_frame_2_hole_0: 'melhole_0 ;
        mutable __melhole_frame_2_slot_0: Melhole.View.input ;
        mutable __melhole_frame_2_slot_1: Melhole.View.input }[@@ocaml.warning
                                                                "-34-69"]
      let __melhole_template_3 =
        Melhole.View.template
          (Melhole.Template.html "<span class=\"greeting\"></span>")
          {
            Js.Fn.I1 =
              (fun __melhole_node ->
                 {
                   __melhole_frame_2_hole_0 =
                     (Melhole.Template.element __melhole_node);
                   __melhole_frame_2_slot_0 = Melhole.View.unset;
                   __melhole_frame_2_slot_1 = Melhole.View.unset
                 })
          }
          {
            Melhole.View.placed = None;
            released = None;
            forgotten =
              (Some
                 {
                   Js.Fn.I1 =
                     (fun __melhole_frame ->
                        __melhole_frame.__melhole_frame_2_slot_0 <-
                          (Melhole.View.Input Melhole.View.unset);
                        __melhole_frame.__melhole_frame_2_slot_1 <-
                          (Melhole.View.Input Melhole.View.unset))
                 })
          }
      let makeProps =
        ((fun ~name:(name as __melhole_prop_0) ?key:__melhole_key () ->
            let __melhole_element =
              React.of_child
                (Melhole.View.pure __melhole_component_1
                   [|(Melhole.View.Input __melhole_prop_0)|]
                   (fun () ->
                      React.to_child
                        (React.of_child
                           (Melhole.View.compiled __melhole_template_3
                              {
                                Js.Fn.I1 =
                                  (fun __melhole_frame ->
                                     ((let __melhole_hole_0 =
                                         __melhole_frame.__melhole_frame_2_hole_0 in
                                       let __melhole_changed_0 =
                                         Melhole.View.check
                                           __melhole_frame.__melhole_frame_2_slot_0
                                           name in
                                       __melhole_frame.__melhole_frame_2_slot_0
                                         <- (Melhole.View.Input name);
                                       if
                                         __melhole_changed_0 ==
                                           Melhole.View.Changed
                                       then
                                         (let __melhole_value =
                                            ("Hello, " ^ name : string) in
                                          Melhole.View.put_sole_text
                                            __melhole_frame.__melhole_frame_2_slot_1
                                            __melhole_hole_0
                                            (Melhole.Dom_api.shown_string
                                               __melhole_value);
                                          __melhole_frame.__melhole_frame_2_slot_1
                                            <-
                                            (Melhole.View.Input __melhole_value));
                                       ())
                                     [@ocaml.warning "-26-27"]))
                              })))) in
            (React.Props
               (match __melhole_key with
                | None -> __melhole_element
                | Some key ->
                    React.of_child
                      (Melhole.View.with_key key
                         (React.to_child __melhole_element))) : < name: unit  
                                                                  > 
                                                                  React.props))
        [@warning "-16"])
      external make :
        < name: unit   >  React.props -> React.element = "%identity"[@@melhole.inline
                                                                      (2,
                                                                      (fun
                                                                      ~name ()
                                                                      ->
                                                                      ((span ()
                                                                      ~children:
                                                                      [
                                                                      React.string
                                                                      ("Hello, "
                                                                      ^ name)]
                                                                      ~className:"greeting")
                                                                      [@JSX ])))]
    end

Errors point at the source:

  $ cat > unknown.ml <<'EOF'
  > let x = ((div ~colour:"red" ()) [@JSX])
  > EOF
  $ ./pp.exe -impl unknown.ml
  File "unknown.ml", line 1, characters 22-27:
  1 | let x = ((div ~colour:"red" ()) [@JSX])
                            ^^^^^
  Error: melact: <div> has no prop colour
  [1]

An interpolated string is the concatenation melange.ppx makes of it, before anything reads it, so
the attribute is a hole that reads path and the template holds no text of it:

  $ cat > interpolated.ml <<'EOF'
  > let make ~id = let path = "#" ^ id in ((div ~title:{j|url("$path")|j} ~children:[] ()) [@JSX]) [@@react.component]
  > EOF
  $ ./pp.exe -impl interpolated.ml | grep -E 'Template.html|Stdlib\.\^|check'
        Melhole.View.template (Melhole.Template.html "<div></div>")
                                         Melhole.View.check
Lazy loading is a prop of <img> and <iframe>:

  $ cat > lazy.ml <<'EOF'
  > let image ~src = ((img ~src ~loading:"lazy" ()) [@JSX])
  > let frame ~src = ((iframe ~src ~loading:"lazy" ()) [@JSX])
  > EOF
  $ ./pp.exe -impl lazy.ml | grep -c loading
  2

The right of ## is a field name: it stays as written under open React, in the keyed-hook rewrite
and next to a local of the same name:

  $ cat > sent.ml <<'EOF'
  > let make ~props = React.(let (x, _) = useState (fun () -> props##string) in string (props##useState ^ x)) [@@react.component]
  > let shown ~context = React.(string ((useContext context)##null)) [@@react.component]
  > let tip () =
  >   let base = React.useContext context in
  >   let label j = string_of_int (j + base) in
  >   ((Tip.createElement ~renderTooltip:(fun props _default -> React.string (label (int_of_string props##label))) ~children:[] ()) [@JSX])
  > [@@react.component]
  > EOF
  $ ./pp.exe -impl sent.ml | tr -s " \n" "  " | grep -o "## [a-zA-Z(.]*"
  ## string
  ## useState
  ## null
  ## label
  $ cat > opened.ml <<'EOF'
  > open React
  > let make ~props = string (props##useState) [@@react.component]
  > let plain props = props##useState
  > EOF
  $ ./pp.exe -impl opened.ml | tr -s " \n" "  " | grep -o "## [a-zA-Z(.]*"
  ## useState
  ## useState

A component without props keeps a valid parsetree when the compiler checks the rewriter's output,
as under staged_pps: its inline fact takes ():

  $ cat > bare.ml <<'EOF'
  > let make () = ((div ~children:[ React.string "bare" ] ()) [@JSX]) [@@react.component]
  > EOF
  $ ocamlc -stop-after parsing -ppx './pp.exe --as-ppx' bare.ml

Hooks keep their order: the hook alert is off in the file and back on in branches, loops and
callbacks of a component, so a hook called there is reported by the type checker, through any alias:

  $ cat > rules.ml <<'EOF'
  > let make ~flag =
  >   let count, setCount = React.useState (fun () -> 0) in
  >   let extra = if flag then 1 else 0 in
  >   ((button ~onClick:(fun _ -> setCount (fun n -> n + extra)) ~children:[ React.int count ] ()) [@JSX])
  > [@@react.component]
  > EOF
  $ ./pp.exe -impl rules.ml | grep -n "alert"
  1:[@@@alert "-hook"]
  62:                           ((fun () -> 0)[@alert "+hook"]) in
  69:                             [@alert "+hook"])
  74:                                  then ((1)[@alert "+hook"])
  75:                                  else ((0)[@alert "+hook"])))
  76:                             [@alert "+hook"]) in
  82:                           [@alert "+hook"])
  127:                                                        [@alert "+hook"]))
  128:                                                    [@alert "+hook"])

Values written in props are cached as an expression whose first branch returns the kept value,
so the type the prop expects reaches the value in the branch that stores it, and the bare
constructors and labels of a type declared in a module that is not opened resolve; a value that
reads mutable state while rendering is left as written:

  $ cat > props.ml <<'EOF'
  > let make () =
  >   let n, _ = React.useState (fun () -> 0) in
  >   ((Box.createElement ~style:{ pad = n; tone = Strong 1 } ~tone:Soft ~pick:(fun () -> Strong n)
  >       ~pair:(Soft, !Box.outside) ~children:[] ()) [@JSX])
  > [@@react.component]
  > EOF
  $ ./pp.exe -impl props.ml | sed -n '/Box.make/,/())))) in/p'
                         Box.make
                           (Box.makeProps
                              ~style:(let __melact_found =
                                        Melact_runtime.Memo.lookup1
                                          __melact_memo 0 n in
                                      match Melact_runtime.Memo.kept
                                              __melact_found
                                      with
                                      | Some __melact_kept -> ((__melact_kept)
                                          [@alert "+hook"])
                                      | None ->
                                          ((Melact_runtime.Memo.store
                                              __melact_memo 1 __melact_found
                                              { pad = n; tone = (Strong 1) })
                                          [@alert "+hook"])) ~tone:Soft
                              ~pick:(let __melact_found =
                                       Melact_runtime.Memo.lookup1
                                         __melact_memo 2 n in
                                     match Melact_runtime.Memo.kept
                                             __melact_found
                                     with
                                     | Some __melact_kept -> ((__melact_kept)
                                         [@alert "+hook"])
                                     | None ->
                                         ((Melact_runtime.Memo.store
                                             __melact_memo 3 __melact_found
                                             ((fun () -> Strong n)
                                             [@alert "+hook"]))
                                         [@alert "+hook"]))
                              ~pair:(Soft, (!Box.outside)) ())))) in

Bindings to npm's react: dependencies typed as an n-tuple pick the hook with n dependencies, an
array the one with an array; uses below become Melact's hooks with their own keys, and the binding
stays as a definition other files can call, with no limit on the number of dependencies:

  $ cat > npm.ml <<'EOF'
  > external useEffect3 : (unit -> (unit -> unit) option) -> 'a * 'b * 'c -> unit = "useEffect" [@@mel.module "react"]
  > external useEffect8 : (unit -> (unit -> unit) option) -> int array -> unit = "useEffect" [@@mel.module "react"]
  > let use a = useEffect3 (fun () -> None) (a, "x", 1.0); useEffect8 (fun () -> None) [| a; 1; 2; 3; 4; 5; 6; 7 |]
  > EOF
  $ ./pp.exe -impl npm.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let melact_key_useEffect3 = Melact_runtime.Hook.key ()[@@warning "-32"]
  let ((useEffect3)[@melhole.hook
                     (4, 1, [], [`Position 0; `Position 1], `Unread)])
    =
    fun _melact_argument_0 _melact_argument_1 ->
      React.useEffect3 (Melact_runtime.Hook.unchecked melact_key_useEffect3)
        _melact_argument_0 _melact_argument_1[@@warning "-32"]
  let melact_key_useEffect8 = Melact_runtime.Hook.key ()[@@warning "-32"]
  let ((useEffect8)[@melhole.hook
                     (4, 1, [], [`Position 0; `Position 1], `Unread)])
    =
    fun _melact_argument_0 _melact_argument_1 ->
      React.useEffect1 (Melact_runtime.Hook.unchecked melact_key_useEffect8)
        _melact_argument_0 _melact_argument_1[@@warning "-32"]
  let __melhole_hook_1 =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let __melhole_hook_2 =
    (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)
  let ((use)[@melhole.hook (4, 2, [], [], `Unread)]) =
    fun a ->
      (React.useEffect3 (Melact_runtime.Hook.unchecked __melhole_hook_1))
        (fun () -> None) (a, "x", 1.0);
      (React.useEffect1 (Melact_runtime.Hook.unchecked __melhole_hook_2))
        (fun () -> None) [|a;1;2;3;4;5;6;7|]

A tuple longer than the numbered hooks take is passed as the array it is in JavaScript, and uses
call the binding's definition:

  $ cat > long.ml <<'EOF'
  > external useMemo8 : (unit -> 'v) -> 'a * 'b * 'c * 'd * 'e * 'f * 'g * 'h -> 'v = "useMemo" [@@mel.module "react"]
  > let use a = useMemo8 (fun () -> a) (a, 1, 2, 3, 4, 5, 6, "x")
  > EOF
  $ ./pp.exe -impl long.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let melact_key_useMemo8 = Melact_runtime.Hook.key ()[@@warning "-32"]
  let ((useMemo8)[@melhole.hook (4, 1, [], [], `Unread)]) =
    fun _melact_argument_0 _melact_argument_1 ->
      React.useMemo1 (Melact_runtime.Hook.unchecked melact_key_useMemo8)
        _melact_argument_0 (Melact_runtime.Hook.listed _melact_argument_1)
    [@@warning "-32"]
  let ((use)[@melhole.hook (4, 1, [], [], `Unread)]) =
    fun a -> useMemo8 (fun () -> a) (a, 1, 2, 3, 4, 5, 6, "x")

Bindings to npm React's element functions that return a React.element become Melact's elements: a
string tag builds a DOM element from the props object, a component is called with its props:

  $ cat > elements.ml <<'EOF'
  > external createElement : string -> < .. > Js.t -> React.element = "createElement" [@@mel.module "react"]
  > external jsx : string -> < .. > Js.t -> ?key:string -> unit -> React.element = "jsx" [@@mel.module "react/jsx-runtime"]
  > type real
  > external own : string -> < .. > Js.t -> real = "createElement" [@@mel.module "react"] [@@melact.npm]
  > let make () = createElement "h1" [%mel.obj { id = "x" }]
  > EOF
  $ ./pp.exe -impl elements.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  let createElement _melact_argument_0 _melact_argument_1 =
    Melact_npm.created _melact_argument_0 _melact_argument_1 [||][@@warning
                                                                   "-32"]
  let jsx _melact_argument_0 _melact_argument_1 ?key:_melact_argument_2
    _melact_argument_3 =
    Melact_npm.keyed
      (Melact_npm.created _melact_argument_0 _melact_argument_1 [||])
      _melact_argument_2[@@warning "-32"]
  type real
  external own : string -> < .. >  Js.t -> real = "createElement"[@@mel.module
                                                                   "react"]
  [@@melact.npm ]
  let make () = createElement "h1" ([%mel.obj { id = "x" }])

A binding to npm's Fragment with a type of its own is left alone:

  $ cat > fragment.ml <<'EOF'
  > type elementType
  > external fragmentType : elementType = "Fragment" [@@mel.module "react"]
  > let a = fragmentType
  > EOF
  $ ./pp.exe -impl fragment.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  type elementType
  external fragmentType : elementType = "Fragment"[@@mel.module "react"]
  let a = fragmentType

A [@react.component] external binds a component of a JavaScript React library. It becomes a component
that renders the library's own code on melact.compat, npm's React API on Melact's runtime:

  $ cat > external.ml <<'EOF'
  > module Ext = struct
  >   external make : src:string -> loop:bool -> React.element = "Thing" [@@mel.module "some-lib"] [@@react.component]
  > end
  > EOF
  $ ./pp.exe -impl external.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  module Ext =
    struct
      include
        struct
          external makeProps :
            src:string ->
              loop:bool -> ?key:string -> unit -> Melact_compat.Bridge.props =
              ""[@@mel.obj ]
          external make__foreign : Melact_compat.Bridge.foreign = "Thing"
          [@@mel.module "some-lib"]
          let make props = Melact_compat.Bridge.mount make__foreign props
        end
    end

Lists in the forms reason-react code writes them, piped or not, compile to keyed loops, also Reason's
`items->Belt.Array.map(f)->React.array`, which refmt parses as `(items |. Belt.Array.map) f` and
melange.ppx may turn into `(Belt.Array.map items) f`; a row that reads its index is numbered, one
that ignores it is not:

  $ cat > forms.ml <<'EOF'
  > let piped items = ((ul ~children:[ items |. Belt.Array.map (fun x -> ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX])) |. React.array ] ()) [@JSX])
  > let last items = ((ul ~children:[ items |> Array.map (fun x -> ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX])) |> React.array ] ()) [@JSX])
  > let labelled items = ((ul ~children:[ items |. Js.Array.map ~f:(fun x -> ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX])) |. React.array ] ()) [@JSX])
  > let numbered items = ((ul ~children:[ Array.mapi (fun i x -> ((Row.createElement ~key:x ~v:i ~children:[] ()) [@JSX])) items |. React.array ] ()) [@JSX])
  > let belt_numbered items = ((ul ~children:[ items |. Belt.Array.mapWithIndex (fun i x -> ((Row.createElement ~key:x ~v:i ~children:[] ()) [@JSX])) |. React.array ] ()) [@JSX])
  > let js_numbered items = ((ul ~children:[ items |. Js.Array.mapi ~f:(fun x i -> ((Row.createElement ~key:x ~v:i ~children:[] ()) [@JSX])) |. React.array ] ()) [@JSX])
  > let unused items = ((ul ~children:[ Array.mapi (fun _ x -> ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX])) items |. React.array ] ()) [@JSX])
  > let reason items = ((ul ~children:[ ((items |. Belt.Array.map) (fun x -> ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX]))) |. React.array ] ()) [@JSX])
  > let reason_numbered items = ((ul ~children:[ ((items |. Belt.Array.mapWithIndex) (fun i x -> ((Row.createElement ~key:x ~v:i ~children:[] ()) [@JSX]))) |. React.array ] ()) [@JSX])
  > let reason_desugared items = ((ul ~children:[ React.array ((Belt.Array.map items) (fun x -> ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX]))) ] ()) [@JSX])
  > let branched wide items = ((ul ~children:[ (match wide with true -> React.null | false -> React.array (Array.map (fun x -> ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX])) items)) ] ()) [@JSX])
  > let chosen wide items = ((ul ~children:[ (if wide then React.null else React.array (Array.mapi (fun i x -> ((Row.createElement ~key:x ~v:i ~children:[] ()) [@JSX])) items)) ] ()) [@JSX])
  > EOF
  $ ./pp.exe -impl forms.ml | grep -o "Melhole.View.Items\\|Melhole.View.Numbered"
  Melhole.View.Items
  Melhole.View.Items
  Melhole.View.Items
  Melhole.View.Numbered
  Melhole.View.Numbered
  Melhole.View.Numbered
  Melhole.View.Items
  Melhole.View.Items
  Melhole.View.Numbered
  Melhole.View.Items
  Melhole.View.Items
  Melhole.View.Numbered

An unqualified `Array` or `List` may be an opened one, like Belly's, made of Belt's that takes the
collection first and whose `mapi` passes the item before the index, or a module of the project or a
`-open` flag, which a file does not show, so the row of an unqualified `map` is the argument written
as a function, inline or by a let. A collection-first `mapi`, and a `map` neither of whose
arguments is seen to be a function, stay as written:

  $ cat > opened.ml <<'EOF'
  > let first items = ((ul ~children:[ items |. Array.map (fun x -> ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX])) |. React.array ] ()) [@JSX])
  > let direct items = ((ul ~children:[ React.array (Array.map items (fun x -> ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX]))) ] ()) [@JSX])
  > let listed items = ((ul ~children:[ React.list (List.map items (fun x -> ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX]))) ] ()) [@JSX])
  > let bound items = let row x = ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX]) in ((ul ~children:[ items |. Array.map row |. React.array ] ()) [@JSX])
  > let stdlib items = ((ul ~children:[ React.array (Array.map (fun x -> ((Row.createElement ~key:x ~v:x ~children:[] ()) [@JSX])) items) ] ()) [@JSX])
  > let numbered items = ((ul ~children:[ items |. Array.mapi (fun x i -> ((Row.createElement ~key:x ~v:i ~children:[] ()) [@JSX])) |. React.array ] ()) [@JSX])
  > let unseen items row = ((ul ~children:[ items |. Array.map row |. React.array ] ()) [@JSX])
  > EOF
  $ ./pp.exe -impl opened.ml | tr -s ' \n' ' ' | grep -o "let [a-z]* items\|Melhole.View.each __melhole_site_[0-9]* Melhole.View.[A-Za-z]* [a-z]*\|(items |. (Array.mapi\? [(a-z]*"
  let first items
  Melhole.View.each __melhole_site_1 Melhole.View.Items items
  let direct items
  Melhole.View.each __melhole_site_4 Melhole.View.Items items
  let listed items
  Melhole.View.each __melhole_site_7 Melhole.View.Items items
  let bound items
  Melhole.View.each __melhole_site_10 Melhole.View.Items items
  let stdlib items
  Melhole.View.each __melhole_site_13 Melhole.View.Items items
  let numbered items
  (items |. (Array.mapi (fun
  let unseen items
  (items |. (Array.map row

A row function bound by a let in a component is kept while the sources it reads stay (the update
graph's memory, below) and still compiles to a loop:

  $ cat > letrow.ml <<'EOF'
  > let make ~items =
  >   let chosen, setChosen = React.useState (fun () -> "") in
  >   let row item = ((li ~key:item ~className:(if item = chosen then "on" else "") ~onClick:(fun _ -> setChosen (fun _ -> item)) ~children:[ React.string item ] ()) [@JSX]) in
  >   ((ul ~children:[ React.array (Array.map row items) ] ()) [@JSX])
  > [@@react.component]
  > EOF
  $ ./pp.exe -impl letrow.ml | grep -o "Memo.graph\|Memo.lookup2\|Melhole.View.rows\|melhole.cached"
  Memo.graph
  Melhole.View.rows

A memo cell is an application, so the function it keeps has one type, where a let-bound function
is polymorphic and reason-react lets it serve props of two types. A function passed to two
different props, with an argument that has no closed type written on it, is still kept, and each
use of it gets its own type from a copy that only types it: `if false then copy else Stdlib.Obj.magic f`,
which Melange folds to `f` and whose copy it drops. One passed to the same prop of DOM tags has one
type and is kept as it is:

  $ cat > general.ml <<'EOF'
  > let make ~busy ~onClose =
  >   let close _ = if busy then () else onClose () in
  >   let blur _ = onClose () in
  >   React.useEffect1 (fun () -> None) [| busy |];
  >   ((div ~children:[ ((Modal.createElement ~onClose:close ~children:[] ()) [@JSX]); ((Button.createElement ~onClick:close ~children:[] ()) [@JSX]); ((input ~onBlur:blur ()) [@JSX]); ((textarea ~onBlur:blur ()) [@JSX]) ] ()) [@JSX])
  > [@@react.component]
  > EOF
  $ ./pp.exe -impl general.ml | tr -s ' \n' ' ' | grep -o "let __melact_typed_[a-z]* = \|let \(close\|blur\) = let __melact_found = Melact_runtime.Memo.[a-z0-9]*\|~on[A-Za-z]*:(if false[^)]*)"
  let __melact_typed_close = 
  let close = let __melact_found = Melact_runtime.Memo.lookup2
  let blur = let __melact_found = Melact_runtime.Memo.lookup1
  ~onClose:(if false then __melact_typed_close else Stdlib.Obj.magic close)
  ~onClick:(if false then __melact_typed_close else Stdlib.Obj.magic close)

That holds even for an argument the function reads, or one whose result is annotated; one whose
argument is given a closed type needs no copy:

  $ cat > open.ml <<'EOF'
  > let make ~busy ~onClose =
  >   let read e = ignore e; if busy then () else onClose () in
  >   let stop e = ReactEvent.Synthetic.stopPropagation e; if busy then () else onClose () in
  >   let returned _ : unit = if busy then () else onClose () in
  >   let typed (_ : ReactEvent.Mouse.t) = if busy then () else onClose () in
  >   React.useEffect1 (fun () -> None) [| busy |];
  >   ((div ~children:[ ((Modal.createElement ~onClose:read ~children:[] ()) [@JSX]); ((Button.createElement ~onClick:read ~children:[] ()) [@JSX]); ((Clicked.createElement ~onClick:stop ~children:[] ()) [@JSX]); ((Keyed.createElement ~onKeyDown:stop ~children:[] ()) [@JSX]); ((Modal.createElement ~onClose:returned ~children:[] ()) [@JSX]); ((Button.createElement ~onClick:returned ~children:[] ()) [@JSX]); ((Clicked.createElement ~onClick:typed ~children:[] ()) [@JSX]); ((Button.createElement ~onClick:typed ~children:[] ()) [@JSX]) ] ()) [@JSX])
  > [@@react.component]
  > EOF
  $ ./pp.exe -impl open.ml | tr -s ' \n' ' ' | grep -o "let __melact_typed_[a-z]* = \|let \(read\|stop\|returned\|typed\) = let __melact_found = Melact_runtime.Memo.[a-z0-9]*"
  let __melact_typed_read = 
  let read = let __melact_found = Melact_runtime.Memo.lookup2
  let __melact_typed_stop = 
  let stop = let __melact_found = Melact_runtime.Memo.lookup2
  let __melact_typed_returned = 
  let returned = let __melact_found = Melact_runtime.Memo.lookup2
  let typed = let __melact_found = Melact_runtime.Memo.lookup2

A row whose prop picks it by key gets a selector, in a numbered loop too, where the key can be the
index:

  $ cat > selected.ml <<'EOF'
  > let make ~items ~chosen = ((ul ~children:[ Array.mapi (fun i x -> ((Row.createElement ~key:x ~tone:(match chosen with Some k when k = i -> "on" | _ -> "") ~children:[] ()) [@JSX])) items |. React.array ] ()) [@JSX])
  > [@@react.component]
  > let plain ~items ~chosen = ((ul ~children:[ items |. Belt.Array.map (fun x -> ((Row.createElement ~key:x ~tone:(if x = chosen then "on" else "") ~children:[] ()) [@JSX])) |. React.array ] ()) [@JSX])
  > EOF
  $ ./pp.exe -impl selected.ml | tr -s ' \n' ' ' | grep -o "Melhole.View.each __melhole_site_[0-9]* Melhole.View.[A-Za-z]*\|Melhole.View.selector Melhole.View.[A-Za-z]*\|Js.Fn.I2 = (fun __melhole_item __melhole_index -> ((let [^}]*"
  Melhole.View.each __melhole_site_3 Melhole.View.Numbered
  Melhole.View.selector Melhole.View.Structural
  Js.Fn.I2 = (fun __melhole_item __melhole_index -> ((let i = __melhole_index in let x = __melhole_item in i) [@ocaml.warning "-26-27"])) 
  Melhole.View.each __melhole_site_7 Melhole.View.Items
  Melhole.View.selector Melhole.View.Structural
  Js.Fn.I2 = (fun __melhole_item __melhole_index -> ((let x = __melhole_item in x) [@ocaml.warning "-26-27"])) 

A component without hooks of the same file is spliced into the row of a list, so the list compiles
to rows of one template; in a child slot or as a value it stays a component, so its DOM writes keep
their round, after the layout reads of the components rendered before it:

  $ cat > inlined.ml <<'EOF'
  > module Row = struct
  >   let make = React.memo (fun ~item -> ((li ~children:[ React.string item ] ()) [@JSX])) [@@react.component]
  > end
  > let rows items = ((ul ~children:[ React.array (Array.map (fun item -> ((Row.createElement ~key:item ~item ~children:[] ()) [@JSX])) items) ] ()) [@JSX])
  > let slot = ((ul ~children:[ ((Row.createElement ~item:"a" ~children:[] ()) [@JSX]) ] ()) [@JSX])
  > let value = ((Row.createElement ~item:"b" ~children:[] ()) [@JSX])
  > EOF
  $ ./pp.exe -impl inlined.ml | grep -o "Melhole.View.rows\|Melhole.View.each\|Row.makeProps"
  Melhole.View.rows
  Row.makeProps
  Row.makeProps

A custom hook whose body is pure and calls its hooks at its top level carries how many hook slots it
takes, so that a component calling it, in this file or in another module under staged_pps, keeps its
update graph; the component numbers the hook's state cells after its own slots:

  $ cat > tally.ml <<'EOF'
  > let useTally start =
  >   let count, setCount = React.useState (fun () -> start) in
  >   let bump = React.useCallback0 (fun by -> setCount (fun count -> count + by)) in
  >   (count, bump)
  > let make () =
  >   let left, bump = useTally 0 in
  >   ((button ~onClick:(fun _ -> bump 1) ~children:[ React.int left ] ()) [@JSX])
  > [@@react.component]
  > EOF
  $ ./pp.exe -impl tally.ml | grep -o "melhole.hook ([0-9], [0-9])\|Component.pure\|Instance.changed\|Memo.graph __melact_memo [0-9]* __melact_changed [0-9]*"
  Component.pure
  Instance.changed

Under -foreign-engine island, a bound component goes to an island, imported as melact-island:<package>; one
of a package whose hooks the same file binds stays on melact.compat with them; [@melact.engine] decides for
one external:

  $ cat > engines.ml <<'EOF'
  > module Chart = struct
  >   external make : data:int array -> React.element = "LineChart" [@@mel.module "recharts"] [@@react.component]
  > end
  > module Provider = struct
  >   external make : children:React.element -> React.element = "DndProvider" [@@mel.module "react-dnd"] [@@react.component]
  > end
  > external useDrag : unit -> int = "useDrag" [@@mel.module "react-dnd"]
  > module Marked = struct
  >   external make : unit -> React.element = "Widget" [@@mel.module "widgets"] [@@react.component] [@@melact.engine compat]
  > end
  > EOF
  $ ./pp.exe -foreign-engine island -impl engines.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  module Chart =
    struct
      include
        struct
          external makeProps :
            data:int array -> ?key:string -> unit -> Melact_island.Bridge.props
              = ""[@@mel.obj ]
          external make__foreign : Melact_island.Bridge.foreign = "LineChart"
          [@@mel.module "melact-island:recharts"]
          let make props = Melact_island.Bridge.mount make__foreign props
        end
    end
  module Provider =
    struct
      include
        struct
          external makeProps :
            children:React.element ->
              ?key:string -> unit -> Melact_compat.Bridge.props = ""[@@mel.obj
                                                                      ]
          external make__foreign : Melact_compat.Bridge.foreign = "DndProvider"
          [@@mel.module "react-dnd"]
          let make props = Melact_compat.Bridge.mount make__foreign props
        end
    end
  external useDrag : unit -> int = "useDrag"[@@mel.module "react-dnd"]
  module Marked =
    struct
      include
        struct
          external makeProps :
            ?key:string -> unit -> Melact_compat.Bridge.props = ""[@@mel.obj ]
          external make__foreign : Melact_compat.Bridge.foreign = "Widget"
          [@@mel.module "widgets"]
          let make props = Melact_compat.Bridge.mount make__foreign props
        end
    end

A hook runs in the component that calls it, so it cannot be marked for an island:

  $ cat > hook_island.ml <<'EOF'
  > external useThing : unit -> int = "useThing" [@@mel.module "things"] [@@melact.engine island]
  > EOF
  $ ./pp.exe -foreign-engine island -impl hook_island.ml
  File "hook_island.ml", line 1, characters 0-93:
  1 | external useThing : unit -> int = "useThing" [@@mel.module "things"] [@@melact.engine island]
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
  Error: melact: useThing is not a component: a hook runs in the component that calls it, on melact.compat, never on an island
  [1]

A binding to npm's react that Melact cannot replace is a compile error, since a Melact app does not run
npm's React; [@@melact.npm] keeps one on purpose:

  $ cat > leftover.ml <<'EOF'
  > external useSyncExternalStoreWithSelector : (unit -> unit) -> int = "useSyncExternalStoreWithSelector" [@@mel.module "react"]
  > EOF
  $ ./pp.exe -impl leftover.ml
  File "leftover.ml", line 1, characters 0-125:
  1 | external useSyncExternalStoreWithSelector : (unit -> unit) -> int = "useSyncExternalStoreWithSelector" [@@mel.module "react"]
      ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
  Error: melact: useSyncExternalStoreWithSelector binds npm's react directly, which a Melact app does not run, and Melact has no useSyncExternalStoreWithSelector of this type to put in its place: call Melact's React, or add [@@melact.npm] to keep the import on purpose
  [1]
  $ cat > kept.ml <<'EOF'
  > external renderToString : int -> string = "renderToString" [@@mel.module "react-dom/server"] [@@melact.npm]
  > EOF
  $ ./pp.exe -impl kept.ml
  [@@@alert "-hook"]
  let () = React.reason_react_is_also_in_this_build_remove_it ()
  external renderToString : int -> string = "renderToString"[@@mel.module
                                                              "react-dom/server"]
  [@@melact.npm ]
