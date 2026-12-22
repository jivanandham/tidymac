//! The C headers and the Swift bridge are written by hand. A function missing from
//! one of them only shows up as a link error on a Mac, so compare the names here.

use std::collections::BTreeSet;
use std::path::Path;

fn read(relative: &str) -> String {
    let path = Path::new(env!("CARGO_MANIFEST_DIR")).join(relative);
    std::fs::read_to_string(&path).unwrap_or_else(|e| panic!("{}: {}", path.display(), e))
}

/// Every `tidymac_…` name directly following `before` in `text`.
fn names(text: &str, before: &str) -> BTreeSet<String> {
    text.split(before)
        .skip(1)
        .filter(|rest| rest.starts_with("tidymac_"))
        .map(|rest| {
            rest.chars()
                .take_while(|c| c.is_ascii_alphanumeric() || *c == '_')
                .collect()
        })
        .collect()
}

fn header_names(text: &str) -> BTreeSet<String> {
    text.lines()
        .filter(|l| !l.trim_start().starts_with("//"))
        .filter_map(|l| {
            let start = l.find("tidymac_")?;
            let len = l[start..].find('(')?;
            Some(l[start..start + len].to_string())
        })
        .collect()
}

#[test]
fn headers_and_swift_match_the_rust_exports() {
    let rust = names(&read("src/ffi.rs"), "extern \"C\" fn ");
    assert!(rust.len() > 30, "parser found only {} exports", rust.len());

    let header = read("ffi/tidymac.h");
    assert_eq!(rust, header_names(&header), "ffi/tidymac.h");
    assert_eq!(
        header,
        read("TidyMac/Libraries/tidymac.h"),
        "the two header copies differ"
    );
    let swift = names(
        &read("TidyMac/Sources/Bridge/TidyMacBridge.swift"),
        "@_silgen_name(\"",
    );
    assert_eq!(rust, swift, "TidyMacBridge.swift");
}
