module App = {
  [@react.component]
  let make = () => {
  let (message, setMessage) = React.useState(() => "hi");
  let (double, setDouble) = React.useState(() => false);
  let editor: Toggled.editor = Obj.magic("editor");
  <div>
    <button className="say" onClick={_ => setMessage(m => m ++ "!")}> {React.string("say")} </button>
    <CtorAnnot isActive=true />
    <CtorAnnot isActive=false />
    <Notif message />
    <PatternAnnot />
    <Compared data=[|message, "terms"|] id="c" />
    TosUsat.content
    TosUsat.block
    <Fragile cls={"f-" ++ message} title=message />
    <Styled.Link href="/a" activeStyle=Styled.highlighted label={Styled.twice(message)} />
    <Styled.Link href="/b" label="plain" />
    {Styled.bound(~href="/c", ~activeStyle=Styled.highlighted, ())}
    <RemoteView id=message />
    <RemoteRequest.ViaUse1 id=message />
    <RemoteRequest.ViaUse id=message />
    <RemoteRequest.CalledNow id=message />
    <WhenChanged value=message />
    <Modal isOpen={String.length(message) mod 2 == 0} />
    <Chained label=message />
    <Bare />
    <Bare.Inner />
    <Tooltip.Provider value=3> <Tooltip /> </Tooltip.Provider>
    <Interpolated id=message />
    <Rows items=[|{Item.name: message, value: "v1"}, {Item.name: "n2", value: message}|] />
    <Notify label=message />
    <button className="double" onClick={_ => setDouble(d => !d)}> {React.string("double")} </button>
    <Axis double />
    <LocalGadt selection={double ? Selection.Custom(["a", "b", "c"]) : Selection.Top5} />
    <ClientLinks.shown />
    <Preset />
    <Shadowed a={String.length(message)} />
    <Shadowing />
    <LocalGadt.Whole selection={double ? Selection.Custom(["a", "b"]) : Selection.Top5} />
    <Routes />
    <Spread />
    <Hint label="tip"> <button className="hint-trigger"> {React.string("hint")} </button> </Hint>
    <HintCard> <button className="card-trigger"> {React.string("card")} </button> </HintCard>
    <Hint label="cond"> {Render.renderIfTrue(true, <button className="cond-trigger"> {React.string("cond")} </button>)} </Hint>
    <Tabs trigger={<button className="tabs-next"> {React.string("next")} </button>}>
      {double ? <Tabs.Tab name="a" /> : <Tabs.Tab name="b" />}
      <Tabs.Tab name="c" active=true />
    </Tabs>
    <Hint label="gap"> <Gap gap={Adaptive(1, 2)} pad={top: 3} /> </Hint>
    <Hint label="gap"> <Gap pad={top: 4} tone="t" /> </Hint>
    <Gap.Wide> <Gap pad={top: 5} /> </Gap.Wide>
    <Gap.Clear> <Gap pad={top: 6} tone="x" /> </Gap.Clear>
    <Gap.Clear> <Gap pad={top: 7} /> </Gap.Clear>
    <Gap.Clear> <Gap pad={top: 8} tone=?{Some("y")} note=?{Some(Some("n"))} /> </Gap.Clear>
    <Gap.Wide> <Gap pad={top: 9} tone=?None /> </Gap.Wide>
    <Thunked label="thunk"> {React.string("thunked")} </Thunked>
    <Refs />
    <Folded> <Folded.Row label="alpha" /> <Folded.Row label="beta" /> </Folded>
    <Picker> <Picker.Item label="one" /> <Picker.Item label="two" disabled=true /> <Picker.Item label="three" /> </Picker>
    <Picker.Hosts> <b title="first" /> <b title="skip" /> <i title="last" /> </Picker.Hosts>
    <Framed wrapper=Framed.NoWrapper> <button className="framed-plain"> {React.string("plain")} </button> </Framed>
    <Framed wrapper=Framed.Div> <span className="framed-inner"> {React.string("inner")} </span> </Framed>
    <Menu> <Menu.Item label="first" /> <Menu.Item label="second" /> <Menu.Item label="third" /> </Menu>
    <Shared flag=true seed={Obj.magic("seed")} />
    <Looping start={"label": "start", "next": Js.Nullable.null} />
    <Dimensioned width=3 />
    <Omitted> <b className="omitted-alone" /> </Omitted>
    <Omitted extra={<i className="omitted-extra" />}> <b className="omitted-with" /> </Omitted>
    <LocalHook label="k" />
    <Reexported> <b className="reexported" /> </Reexported>
    <Wide p0={message ++ "0"} p1="1" p2="2" p3={message ++ "3"} p4="4" p5="5" p6={message ++ "6"} p7="7" p8="8" p9={message ++ "9"} p10="10" p11="11" p12={message ++ "12"} p13="13" p14="14" p15={message ++ "15"} p16="16" p17="17" p18={message ++ "18"} p19="19" p20="20" p21={message ++ "21"} p22="22" p23="23" p24={message ++ "24"} p25="25" p26="26" p27={message ++ "27"} p28="28" p29="29" />
    <Shape />
    <Across> <b className="across-a" /> <i className="across-b" /> <u className="across-c" /> </Across>
    <Decorated> <button className="decorated-item"> {React.string("decorated")} </button> </Decorated>
    <Pushed extra={<em className="pushed-extra" />}> <b className="pushed-a" /> <i className="pushed-b" /> </Pushed>
    <Passed extra={<em className="passed-extra" />}> <b className="passed-a" /> <i className="passed-b" /> </Passed>
    <Shape.Single> <i className="shape-other" /> </Shape.Single>
    <Flattened> <> <b className="flattened-a" /> <i className="flattened-b" /> </> </Flattened>
    <Flattened> {Optional.renderDefaultNull(Some("c"), name => <u className={"flattened-" ++ name} />)} </Flattened>
    <Flattened> {React.array([|<b key="d" className="flattened-d" />, <i key="e" className="flattened-e" />|])} </Flattened>
    <Flattened> {React.array(Belt.Array.map([|"f", "g"|], name => <b key=name className={"flattened-" ++ name} />))} </Flattened>
    <Flattened> {Optional.keyed([|"h", "j"|], name => name, name => <b className={"flattened-" ++ name} />)} </Flattened>
    <Repeated />
    <Keyring names=[|"x", "y"|] />
    <Unwrapped> {Keyring.keyed([|"k", "m"|], name => name, name => <b className={"unwrapped-" ++ name} />)} </Unwrapped>
    <Unflattened> {Optional.keyed([|"n", "p"|], name => name, name => <b className={"unflattened-" ++ name} />)} </Unflattened>
    <Flattened> {Listing.keyed([|"q", "r"|], name => name, name => <b className={"listing-" ++ name} />)} </Flattened>
    <Flattened> {Same.same([|<b key="s" className="same-s" />, <i key="v" className="same-v" />|])} </Flattened>
    <Flattened> {Same.sameList([<b key="w" className="same-w" />])} </Flattened>
    <Toggled editor items=[|{Toggled.label: "toggled", onToggle: _ => ()}|] />
    <Linked links=[|{Linked.label: "l1", mode: Obj.magic("m")}, {Linked.label: "l2", mode: Obj.magic("m")}|] />
    <Workspaces workspaces=[{Workspaces.name: "w1", plan: Obj.magic("p")}, {Workspaces.name: "w2", plan: Obj.magic("p")}] />
    <Filled />
    <Hinted name="h1" />
    <Contents addon={<em className="contents-addon" />} />
    <Opened />
  </div>;
  };
};

let mount = root => ReactDOM.Client.render(ReactDOM.Client.createRoot(root), <App />);

