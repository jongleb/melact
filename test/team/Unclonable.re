/* Elements given to a label a component clones: an element a helper of another module builds anew (Render.wrapped),
   given alone or in a fragment the component's hooks memoize, or from an array of literals (Render.boxed), or to a
   component of another file that names another's makeProps (Reexported), or to an optional label, in an option given
   as ?extra or alone as extra (Omitted), is reported at build time by the alert unclonable (silenced here, the law reads the compiled calls); JSX, React.null
   in a branch, a clone's result, a literal bound by let, a label passed on, JSX the component's hooks memoize, helpers
   that return one of their arguments or what a function written in the call returns, from another module or this one,
   here or bound by let, are not; nor are a helper of this file that returns a new literal and a render function of this
   file given by name, whose literals the may-analysis sees reach the clone and compiles clonable. Not mounted. */
[@alert "-unclonable"];

module Floating = {
  [@react.component]
  let make = (~children) => React.cloneElement(children, {"title": "floating"});
};

let wrappedChildren = () => <b className="wrapped" />;

let shown = (flag, element) => flag ? element : React.null;

let rendered = value => <b title={string_of_int(value)} />;

module Caller = {
  [@react.component]
  let make = (~flag) => {
    let (count, setCount) = React.useState(() => 0);
    let local = <em />;
    let picked = Render.renderDefaultNull(Some(count), value => <mark title={string_of_int(value)} />);
    let thunked = () => <b className="thunked" />;
    let maybe = flag ? Some(Render.wrapped(<em />)) : None;
    <div>
      <Floating> {thunked()} </Floating>
      <Floating> {wrappedChildren()} </Floating>
      <Floating> {flag ? wrappedChildren() : <i />} </Floating>
      <Floating> <u /> </Floating>
      <Floating> {flag ? <s /> : React.null} </Floating>
      <Floating> {React.cloneElement(<small />, {"title": "cloned"})} </Floating>
      <Floating> local </Floating>
      <Floating> {Render.renderIfTrue(flag, <em />)} </Floating>
      <Floating> {Render.either(flag, <em />, local)} </Floating>
      <Floating> {Render.wrapped(<em />)} </Floating>
      <Floating> <> {Render.wrapped(<em />)} </> </Floating>
      <Floating> {Render.boxed([|<em />|])} </Floating>
      <Floating> {Render.renderDefaultNull(Some(count), value => <em title={string_of_int(value)} />)} </Floating>
      <Floating> {Render.renderSome(Some(count), value => flag ? <em title={string_of_int(value)} /> : local)} </Floating>
      <Floating> {Render.renderDefaultNull(Some(count), rendered)} </Floating>
      <Floating> picked </Floating>
      <Floating> {shown(flag, <strong />)} </Floating>
      <Floating> <button title={string_of_int(count)} onClick={_ => setCount(c => c + 1)} /> </Floating>
      <Reexported> {Render.wrapped(<em />)} </Reexported>
      <Omitted extra=?maybe> <b /> </Omitted>
      <Omitted extra={Render.wrapped(<em />)}> <b /> </Omitted>
    </div>;
  };
};

module Forwarding = {
  [@react.component]
  let make = (~children) => <section> <Floating> children </Floating> </section>;
};
