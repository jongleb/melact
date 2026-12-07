/* Paged packed as a first-class module, as a documentation index packs its pages: whoever calls render through a package
   type that lacks render's fact is never checked, so packing it there is reported at build time by the alert
   unclonable (silenced here, the law reads the compiled calls); a package type that carries the fact is not. Not
   mounted. */
[@alert "-unclonable"];

module type Shown = {let render: React.element => React.element;};

module type Cloning = {
  [@melact.flows [(0, clone)]]
  let render: React.element => React.element;
};

let unannotated: (module Shown) = (module Paged);

let annotated: (module Cloning) = (module Paged);
