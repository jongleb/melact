/* A plain function of another module that clones its parameter, for Across and Decorated: its .cmi says so. */
let decorate = (element, title) => React.cloneElement(element, {"title": title});
