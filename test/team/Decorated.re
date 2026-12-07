/* A component that gives its children to a function of another module that clones them (Decorate.decorate): the
   label is in the component's fact, so its callers compile their literals clonable. */
[@react.component]
let make = (~children) => <div className="decorated"> {Decorate.decorate(children, "decorated")} </div>;
