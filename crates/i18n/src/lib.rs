use fluent_bundle::{FluentBundle, FluentResource};
use fluent_syntax::{ast::Entry, parser};
use std::collections::BTreeSet;

pub const RU: &str = include_str!("../../../assets/locales/ru-RU/ui.ftl");
pub const EN: &str = include_str!("../../../assets/locales/en-US/ui.ftl");

pub struct Messages(FluentBundle<FluentResource>);

impl Messages {
    pub fn new(english: bool) -> Self {
        let (locale, data) = if english {
            ("en-US", EN)
        } else {
            ("ru-RU", RU)
        };
        let mut bundle = FluentBundle::new(vec![
            locale.parse::<unic_langid::LanguageIdentifier>().unwrap(),
        ]);
        bundle
            .add_resource(FluentResource::try_new(data.into()).expect("invalid Fluent file"))
            .expect("duplicate key");
        Self(bundle)
    }

    pub fn text(&self, key: &str) -> Option<String> {
        let value = self.0.get_message(key)?.value()?;
        let mut errors = Vec::new();
        let text = self.0.format_pattern(value, None, &mut errors);
        errors.is_empty().then(|| text.into_owned())
    }
}

pub fn keys(data: &str) -> Result<BTreeSet<&str>, String> {
    let ast = parser::parse(data).map_err(|(_, errors)| format!("{errors:?}"))?;
    let mut keys = BTreeSet::new();
    for entry in ast.body {
        if let Entry::Message(m) = entry {
            if m.value.is_none() || !keys.insert(m.id.name) {
                return Err(m.id.name.into());
            }
        }
    }
    Ok(keys)
}

#[test]
fn parity_and_switch() {
    assert_eq!(keys(RU), keys(EN));
    assert_ne!(
        Messages::new(false).text("drive"),
        Messages::new(true).text("drive")
    );
    assert!(keys("a = x\na = y").is_err());
}
