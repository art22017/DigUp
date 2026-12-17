#[derive(Clone,Copy,PartialEq,Eq)]
pub enum Method {Grab}
impl Method {pub fn name(self)-> &'static str {"grab"}}
pub fn method()->Method {Method::Grab}
pub fn toggle_command()->String {String::new()}
