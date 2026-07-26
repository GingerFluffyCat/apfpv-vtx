// aalink_udp — push aalink's stats file over UDP to the ground station.
//
// WHY THIS EXISTS. aalink writes its live stats (rssi_local/rssi_udp/mcs/target_kbps/...) only
// to a file (EXTERNAL_OSD=1 -> /tmp/aalink_ext.msg). The ground station reached it via HTTP, but
// on the DONGLE path the TCP uplink to the VTX is dead (downlink works, uplink doesn't), so the
// HTTP GET never completes and the aalink line stays blank. MSP works there only because msposd
// PUSHES it over UDP (inbound). This does the same for aalink: read the file, sendto() it over UDP
// to the ground station on a dedicated port. The VTX shell has no UDP-send tool (busybox nc has
// no -u, /dev/udp unsupported by ash, no socat/ncat), hence this ~1-file binary.
//
// Usage:  aalink_udp <dest-ip> [port] [interval-ms] [file]
//   defaults: port 14551, interval 500 ms, file /tmp/aalink_ext.msg
//
// The ground station binds UDP <port> and parses the same key=value payload it used to fetch
// over HTTP — no other change needed there.

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <arpa/inet.h>
#include <sys/socket.h>

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "usage: %s <dest-ip> [port=14551] [interval-ms=500] [file=/tmp/aalink_ext.msg]\n",
                argv[0]);
        return 2;
    }
    const char *ip   = argv[1];
    int         port = (argc > 2) ? atoi(argv[2]) : 14551;
    int         ims  = (argc > 3) ? atoi(argv[3]) : 500;
    const char *path = (argc > 4) ? argv[4] : "/tmp/aalink_ext.msg";
    if (port <= 0 || port > 65535) port = 14551;
    if (ims  <= 0)                 ims  = 500;

    int sock = socket(AF_INET, SOCK_DGRAM, 0);
    if (sock < 0) { perror("socket"); return 1; }

    struct sockaddr_in dst;
    memset(&dst, 0, sizeof(dst));
    dst.sin_family = AF_INET;
    dst.sin_port   = htons((unsigned short) port);
    if (inet_aton(ip, &dst.sin_addr) == 0) {
        fprintf(stderr, "bad dest ip: %s\n", ip);
        return 2;
    }

    // Fire-and-forget: a slow/absent reader must never block us. The datagram is tiny
    // (aalink_ext.msg is a few hundred bytes), so it fits one packet.
    char buf[1400];
    for (;;) {
        FILE *f = fopen(path, "rb");
        if (f) {
            size_t n = fread(buf, 1, sizeof(buf), f);
            fclose(f);
            if (n > 0)
                sendto(sock, buf, n, MSG_DONTWAIT, (struct sockaddr *) &dst, sizeof(dst));
        }
        usleep((useconds_t) ims * 1000);
    }
    return 0;   // not reached
}
