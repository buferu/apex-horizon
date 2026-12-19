use std::{fs, path::Path};
use syn::{Expr, ExprMethodCall, Lit, visit::Visit};
struct Audit;
impl<'ast> Visit<'ast> for Audit {
    fn visit_expr_method_call(&mut self, call: &'ast ExprMethodCall) {
        if [
            "set_text",
            "set_title",
            "set_tooltip_text",
            "set_placeholder",
            "set_placeholder_text",
            "set_accessibility_name",
            "add_item",
        ]
        .contains(&call.method.to_string().as_str())
        {
            for expr in &call.args {
                let mut e = expr;
                while let Expr::Reference(r) = e {
                    e = &r.expr;
                }
                if let Expr::Lit(l) = e {
                    if let Lit::Str(s) = &l.lit {
                        assert!(s.value().is_empty(), "literal in {}", call.method);
                    }
                }
            }
        }
        syn::visit::visit_expr_method_call(self, call);
    }
}
fn scan(root: &Path) {
    for item in fs::read_dir(root).unwrap() {
        let path = item.unwrap().path();
        if path.is_dir() {
            scan(&path);
        } else if path.extension().is_some_and(|e| e == "rs") {
            let source = fs::read_to_string(&path).unwrap();
            Audit.visit_file(&syn::parse_file(&source).unwrap());
        }
    }
}
fn main() {
    let ru = i18n::keys(i18n::RU).unwrap();
    let en = i18n::keys(i18n::EN).unwrap();
    assert!(!ru.is_empty());
    assert_eq!(ru, en);
    for english in [false, true] {
        let messages = i18n::Messages::new(english);
        for key in &ru {
            assert!(messages.text(key).is_some(), "{key}");
        }
    }
    scan(&Path::new(env!("CARGO_MANIFEST_DIR")).join("../../crates"));
    println!("{} matched keys", ru.len());
}
