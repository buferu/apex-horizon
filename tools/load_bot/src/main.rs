use net_protocol::{Sample, Telemetry};
use quinn::{ClientConfig, Endpoint};
use std::{net::SocketAddr, sync::Arc, time::Duration};

async fn exercise(address: SocketAddr, cert: Vec<u8>) -> apex_server::Result<()> {
    let mut roots = rustls::RootCertStore::empty();
    roots.add(cert.into())?;
    let mut endpoint = Endpoint::client("127.0.0.1:0".parse()?)?;
    endpoint.set_default_client_config(ClientConfig::with_root_certificates(Arc::new(roots))?);
    let mut players = Vec::new();
    for room in [1u16, 2, 1] {
        let conn = endpoint.connect(address, "localhost")?.await?;
        let (mut tx, mut rx) = conn.open_bi().await?;
        tx.write_all(&room.to_le_bytes()).await?;
        tx.finish()?;
        let mut id = [0; 4];
        rx.read_exact(&mut id).await?;
        let state = Telemetry {
            id: u32::from_le_bytes(id),
            ..Default::default()
        };
        conn.send_datagram(state.encode().to_vec().into())?;
        players.push((conn, state));
        tokio::time::sleep(Duration::from_millis(50)).await;
    }
    let packet =
        tokio::time::timeout(Duration::from_secs(2), players[0].0.read_datagram()).await??;
    let id = players[2].1.id;
    assert_eq!(Sample::parse(&packet).unwrap().id, id);
    assert!(
        tokio::time::timeout(Duration::from_millis(100), players[1].0.read_datagram())
            .await
            .is_err()
    );
    println!("QUIC: 3 clients, 2 rooms, verified relay and isolation");
    endpoint.close(0u8.into(), b"done");
    Ok(())
}

fn main() -> apex_server::Result<()> {
    let rt = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()?;
    tokio::task::LocalSet::new().block_on(&rt, async {
        exercise(
            "127.0.0.1:4433".parse()?,
            std::fs::read("target/localhost.der")?,
        )
        .await
    })
}
#[test]
fn local_rooms() -> apex_server::Result<()> {
    let rt = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()?;
    tokio::task::LocalSet::new().block_on(&rt, async {
        let (endpoint, cert) = apex_server::bind("127.0.0.1:0".parse()?)?;
        let addr = endpoint.local_addr()?;
        tokio::task::spawn_local(apex_server::serve(endpoint.clone()));
        exercise(addr, cert).await?;
        endpoint.close(0u8.into(), b"done");
        Ok(())
    })
}
