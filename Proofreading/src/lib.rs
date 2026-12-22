use harper_core::linting::{LintGroup, LintKind, Linter, Suggestion};
use harper_core::parsers::PlainEnglish;
use harper_core::spell::FstDictionary;
use harper_core::{Dialect, Document, remove_overlaps};
use serde_json::json;
use std::ffi::{CString, c_char};
use std::sync::{LazyLock, Mutex};

static CHECKER: LazyLock<Mutex<LintGroup>> = LazyLock::new(|| {
    Mutex::new(LintGroup::new_curated(FstDictionary::curated(), Dialect::American))
});

fn check(text: &str) -> Option<CString> {
    let document = Document::new_curated(text, &PlainEnglish);
    let mut lints = CHECKER.lock().ok()?.lint(&document);
    // Don't turn optional prose style preferences into error marks.
    use LintKind::*;
    lints.retain(|l| !matches!(l.lint_kind,
        Enhancement | Style | Readability | Regionalism | Redundancy | Formatting));
    remove_overlaps(&mut lints);

    // Harper spans count Unicode scalar values, TextKit uses UTF-16.
    let mut offsets = Vec::with_capacity(text.len() + 1);
    offsets.push(0);
    for ch in text.chars() {
        offsets.push(offsets.last()? + ch.len_utf16());
    }
    let issues: Vec<_> = lints.into_iter().filter_map(|lint| {
        let start = *offsets.get(lint.span.start)?;
        let end = *offsets.get(lint.span.end)?;
        if end <= start { return None; }
        let suggestions: Vec<String> = lint.suggestions.iter().take(4).map(|s| match s {
            Suggestion::ReplaceWith(replacement) => replacement.iter().collect(),
            Suggestion::InsertAfter(suffix) => text.chars().skip(lint.span.start)
                .take(lint.span.len()).chain(suffix.iter().copied()).collect(),
            Suggestion::Remove => String::new(),
        }).collect();
        Some(json!({
            "start": start, "length": end - start,
            "spelling": matches!(lint.lint_kind, Spelling | Typo),
            "message": lint.message, "suggestions": suggestions
        }))
    }).collect();
    CString::new(serde_json::to_vec(&issues).ok()?).ok()
}

/// # Safety
/// The caller keeps the input readable until the call returns.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn folio_check(bytes: *const u8, length: usize) -> *mut c_char {
    if bytes.is_null() { return std::ptr::null_mut(); }
    std::panic::catch_unwind(|| {
        let input = unsafe { std::slice::from_raw_parts(bytes, length) };
        check(std::str::from_utf8(input).ok()?)
    }).ok().flatten().map(CString::into_raw).unwrap_or(std::ptr::null_mut())
}

/// # Safety
/// Only pass a non-null pointer returned by folio_check, once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn folio_free(result: *mut c_char) {
    if !result.is_null() { drop(unsafe { CString::from_raw(result) }); }
}
