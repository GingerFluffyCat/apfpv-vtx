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

// Real streamed fps — the ACTUAL encoder output rate (incl. any aalink FPS-cut), the way the
// old air-side msposd OSD read it: the data row under the "Fps10s" header in the venc proc
// stats, column 9 (Fps_1s). Returns -1 if unavailable.
static int read_venc_fps(void) {
    FILE *f = fopen("/proc/mi_modules/mi_venc/mi_venc0", "r");
    if (!f) return -1;
    char line[512]; int seen = 0, fps = -1;
    while (fgets(line, sizeof line, f)) {
        if (seen) {
            int col = 0; char *tok;
            for (tok = strtok(line, " \t\r\n"); tok; tok = strtok(NULL, " \t\r\n"))
                if (++col == 9) { fps = (int)(atof(tok) + 0.5); break; }
            break;
        }
        if (strstr(line, "Fps10s")) seen = 1;
    }
    fclose(f);
    return fps;
}

// SoC temperature (°C) from the Sigmastar sensor, same source msposd used. File holds
// "Temperature <N>". Returns -1 if unavailable.
static int read_soc_temp(void) {
    FILE *f = fopen("/sys/devices/virtual/mstar/msys/TEMP_R", "r");
    if (!f) return -1;
    char buf[64]; int t = -1;
    if (fgets(buf, sizeof buf, f)) {
        char *p = strstr(buf, "Temperature");
        if (!p || sscanf(p + 11, "%d", &t) != 1) { if (sscanf(buf, "%d", &t) != 1) t = -1; }
    }
    fclose(f);
    return t;
}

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
            size_t n = fread(buf, 1, sizeof(buf) - 48, f);   // leave room for the appended fields
            fclose(f);
            if (n > 0) {
                // Append the two fields aalink knows but doesn't export: the REAL streamed fps
                // (venc proc) and the SoC temperature. Leading '\n' guards against the file not
                // ending in a newline (the ground parser skips blank lines).
                int r = snprintf(buf + n, sizeof(buf) - n, "\nfps=%d\ntemp_c=%d\n",
                                 read_venc_fps(), read_soc_temp());
                if (r > 0) n += (size_t) r;
                sendto(sock, buf, n, MSG_DONTWAIT, (struct sockaddr *) &dst, sizeof(dst));
            }
        }
        usleep((useconds_t) ims * 1000);
    }
    return 0;   // not reached
}
