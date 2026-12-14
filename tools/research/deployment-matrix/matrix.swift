// matrix.swift
//
// One identical Swift source cross-compiled for every configuration in the
// deployment matrix (iOS 16.0 / 17.0 / 18.0 x -Onone / -O).
//
// Deliberately constrained so Swift 5.8 can compile it against all three
// deployment targets with no OS-version-gated features:
//   * plain arrays and dictionary literals
//   * Optionals
//   * a generic function with a where clause
//   * a protocol with an associated type and a generic-consuming witness
//   * no SwiftUI / no Foundation-OS imports beyond what the stdlib needs.
//
// Because the code never touches any API newer than the minimum SDK, the only
// thing that varies between the three deployment targets is the Swift runtime
// entry-point surface emitted by the compiler, which is exactly what this
// harness exists to measure.

// Reverse-engineered from the recorded objects: one large string-literal
// array. The recorded iOS 18 objects reference ``__StaticArrayStorage`` and
// ``_swift_getTypeByMangledNameInContext2``; the recorded iOS 16 objects use
// ``_swift_getTypeByMangledNameInContext`` and ``_swift_initStaticObject``.
// This source only fixes the input; the comparison must be re-measured.
enum ProbeCase: Int, CaseIterable {
    case c000, c001, c002, c003, c004, c005, c006, c007, c008, c009
    case c010, c011, c012, c013, c014, c015, c016, c017, c018, c019
    case c020, c021, c022, c023, c024, c025, c026, c027, c028, c029
    case c030, c031, c032, c033, c034, c035, c036, c037, c038, c039
    case c040, c041, c042, c043, c044, c045, c046, c047, c048, c049
    case c050, c051, c052, c053, c054, c055, c056, c057, c058, c059
}

let probeNames: [String] = [
    "n00", "n01", "n02", "n03", "n04", "n05",
    "n06", "n07", "n08", "n09", "n10", "n11",
    "n12", "n13", "n14", "n15", "n16", "n17",
    "n18", "n19", "n20", "n21", "n22", "n23",
    "n24", "n25", "n26", "n27", "n28", "n29",
    "n30", "n31", "n32", "n33", "n34", "n35",
    "n36", "n37", "n38", "n39", "n40", "n41",
    "n42", "n43", "n44", "n45", "n46", "n47",
    "n48", "n49", "n50", "n51", "n52", "n53",
    "n54", "n55", "n56", "n57", "n58", "n59",
    "n60", "n61", "n62", "n63", "n64", "n65",
]

@inline(never) func probeTotal() -> Int { probeNames.count }
