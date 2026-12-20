fn main() {
    // RustDesk 会带参数重新执行自身做 hwcodec 探测等子任务，测试被控端入口只处理无参启动，
    // 否则会重复启动 server 抢占 IPC。
    if std::env::args().len() > 1 {
        return;
    }
    let app_name = std::env::var("WL_PEER_APP_NAME").unwrap_or_else(|_| "WhalePeer".to_owned());
    let org = std::env::var("WL_PEER_ORG").unwrap_or_else(|_| "com.whalelink".to_owned());
    println!("starting WhaleLink test peer app_name={} org={}", app_name, org);
    librustdesk::start_whalelink_test_peer(&app_name, &org);
}
