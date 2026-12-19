use net_protocol::Sample;
use quinn::{Connection, Endpoint, ServerConfig};
use std::{
    cell::RefCell,
    collections::HashMap,
    net::SocketAddr,
    rc::Rc,
    time::{Duration, Instant},
};
pub type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;

#[derive(Default)]
struct Lobby {
    // Rooms and cells are part of the key so room traffic cannot leak across lobbies.
    cells: HashMap<(u16, i32, i32), Vec<Connection>>,
}

type Cell = (u16, i32, i32);
impl Lobby {
    fn leave(&mut self, key: Cell, id: usize) {
        if let Some(users) = self.cells.get_mut(&key) {
            users.retain(|c| c.stable_id() != id);
            if users.is_empty() {
                self.cells.remove(&key);
            }
        }
    }
    fn join(&mut self, key: Cell, client: &Connection) {
        self.cells.entry(key).or_default().push(client.clone());
    }
    fn relay(&self, (room, x, z): Cell, sender: usize, packet: bytes::Bytes) {
        let mut sent = 0;
        for i in x - 1..=x + 1 {
            for j in z - 1..=z + 1 {
                if let Some(group) = self.cells.get(&(room, i, j)) {
                    for peer in group {
                        if peer.stable_id() == sender {
                            continue;
                        }
                        if sent >= 32 {
                            return;
                        }
                        let _ = peer.send_datagram(packet.clone());
                        sent += 1;
                    }
                }
            }
        }
    }
}

pub fn bind(address: SocketAddr) -> Result<(Endpoint, Vec<u8>)> {
    if !address.ip().is_loopback() {
        return Err("development server is loopback-only".into());
    }
    let identity = rcgen::generate_simple_self_signed(vec!["localhost".to_owned()])?;
    let cert = identity.cert.der().clone();
    let key = quinn::rustls::pki_types::PrivatePkcs8KeyDer::from(identity.key_pair.serialize_der());
    let mut config = ServerConfig::with_single_cert(vec![cert.clone()], key.into())?;
    let mut transport = quinn::TransportConfig::default();
    transport
        .max_concurrent_bidi_streams(1u8.into())
        .max_concurrent_uni_streams(0u8.into())
        .datagram_receive_buffer_size(Some(16384))
        .datagram_send_buffer_size(16384);
    config.transport_config(std::sync::Arc::new(transport));
    Ok((Endpoint::server(config, address)?, cert.to_vec()))
}

async fn session(client: Connection, users: Rc<RefCell<Lobby>>, id: u32) -> Result<()> {
    let (mut tx, mut rx) =
        tokio::time::timeout(Duration::from_secs(5), client.accept_bi()).await??;
    let mut bytes = [0; 2];
    tokio::time::timeout(Duration::from_secs(5), rx.read_exact(&mut bytes)).await??;
    let room = u16::from_le_bytes(bytes);
    tx.write_all(&id.to_le_bytes()).await?;
    tx.finish()?;
    let mut prev: Option<(Sample, Instant)> = None;
    let mut cell = None;
    while let Ok(packet) = client.read_datagram().await {
        let Some(sample) = Sample::parse(&packet) else {
            continue;
        };
        if sample.id != id {
            continue;
        }
        let now = Instant::now();
        if let Some((last, t)) = prev {
            let dt = now.duration_since(t).as_secs_f64();
            if dt < 0.033 || !last.accepts(sample, dt) {
                continue;
            }
        }
        prev = Some((sample, now));
        let (x, z) = sample.cell();
        let key = (room, x, z);
        let mut lobby = users.borrow_mut();
        if cell != Some(key) {
            if let Some(old) = cell {
                lobby.leave(old, client.stable_id());
            }
            lobby.join(key, &client);
            cell = Some(key);
        }
        lobby.relay(key, client.stable_id(), packet);
    }
    if let Some(old) = cell {
        users.borrow_mut().leave(old, client.stable_id());
    }
    Ok(())
}

pub async fn serve(endpoint: Endpoint) {
    let lobby = Rc::new(RefCell::new(Lobby::default()));
    let mut id = 0u32;
    while let Some(incoming) = endpoint.accept().await {
        if endpoint.open_connections() >= 512 {
            incoming.refuse();
            continue;
        }
        let users = lobby.clone();
        id = id.wrapping_add(1);
        tokio::task::spawn_local(async move {
            if let Ok(client) = incoming.await {
                if let Err(e) = session(client, users, id).await {
                    eprintln!("session {id}: {e}");
                }
            }
        });
    }
}
