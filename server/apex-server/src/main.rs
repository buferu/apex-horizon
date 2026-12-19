fn main() -> apex_server::Result<()> {
    let rt = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()?;
    tokio::task::LocalSet::new().block_on(&rt, async {
        let (endpoint, cert) = apex_server::bind("127.0.0.1:4433".parse()?)?;
        std::fs::create_dir_all("target")?;
        std::fs::write("target/localhost.der", cert)?;
        println!("QUIC {}", endpoint.local_addr()?);
        apex_server::serve(endpoint).await;
        Ok(())
    })
}
