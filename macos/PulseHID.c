// Minimal, nonexclusive HID++ transport for the full-size G913 on LIGHTSPEED.
// Only the receiver's vendor collection is opened. No keyboard or mouse input,
// raw-command API, onboard writes, profile switches, macros or power settings.
#include <IOKit/IOKitLib.h>
#include <IOKit/hid/IOHIDLib.h>
#include <CommonCrypto/CommonDigest.h>
#include <libproc.h>
#include <errno.h>
#include <fcntl.h>
#include <sys/file.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

typedef struct {
    IOHIDDeviceRef device;
    uint8_t buffer[64], request[20], response[20];
    uint8_t slot, tag, identity, rgb, leds, profiles;
    int reply;
    char key[40];
    bool claimed;
    uint8_t colors[211][3];
    bool initialized;
    double lastCheck;
} Link;

static volatile sig_atomic_t stopping;
static void stop(int signalNumber) { (void)signalNumber; stopping = 1; }
static double now(void) { return clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1e9; }

static int number(IOHIDDeviceRef device, CFStringRef property) {
    CFNumberRef obj = IOHIDDeviceGetProperty(device, property);
    int n = 0;
    if (obj && CFGetTypeID(obj) == CFNumberGetTypeID())
        CFNumberGetValue(obj, kCFNumberIntType, &n);
    return n;
}

static bool receiver(IOHIDDeviceRef d) {
    return number(d, CFSTR("VendorID")) == 0x046d &&
           number(d, CFSTR("ProductID")) == 0xc547 &&
           number(d, CFSTR("PrimaryUsagePage")) == 0xff00 &&
           number(d, CFSTR("PrimaryUsage")) == 1 &&
           number(d, CFSTR("MaxInputReportSize")) == 20 &&
           number(d, CFSTR("MaxOutputReportSize")) == 20;
}

static void received(void *context, IOReturn result, void *sender, IOHIDReportType type,
                     uint32_t id, uint8_t *p, CFIndex n) {
    (void)sender;
    Link *link = context;
    const uint8_t *q = link->request;
    if (result || type != kIOHIDReportTypeInput || link->reply ||
        !((id == 0x10 && n == 7) || (id == 0x11 && n == 20)) ||
        p[0] != id || p[1] != q[1]) return;
    if (p[2] == q[2] && p[3] == q[3]) {
        if (q[1] == 0xff && p[4] != q[4]) return;
        if (q[2] == 0 && (q[3] >> 4) == 1 && p[6] != q[6]) return;
        link->reply = (int)n - 4;
    } else if ((p[2] == 0x8f || p[2] == 0xff) && p[3] == q[2] && p[4] == q[3]) {
        link->reply = -(int)p[5];
    } else return;
    memcpy(link->response, p + 4, n - 4);
}

static int exchange(Link *link, uint8_t target, uint8_t index, uint8_t function,
                    const uint8_t *data, size_t count) {
    if (count > 16) return -100;
    uint8_t *q = link->request;
    memset(q, 0, 20);
    memset(link->response, 0, 20);
    link->reply = 0;
    q[0] = count > 3 ? 0x11 : 0x10;
    q[1] = target;
    q[2] = index;
    link->tag = (link->tag % 15) + 1;
    q[3] = target == 0xff ? 0xb5 : (function << 4) | link->tag;
    if (count) memcpy(q + 4, data, count);
    if (IOHIDDeviceSetReport(link->device, kIOHIDReportTypeOutput, q[0], q,
                              count > 3 ? 20 : 7) != kIOReturnSuccess) return -101;
    double until = now() + 0.55;
    while (link->reply == 0 && now() < until)
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.008, true);
    return link->reply;
}

static int query(Link *link, uint8_t index, int function, uint8_t a, uint8_t b, uint8_t c) {
    return exchange(link, link->slot, index, function, (uint8_t[]){a,b,c}, 3);
}

static uint8_t feature(Link *link, unsigned id, int version) {
    if (query(link, 0, 0, id >> 8, id & 255, 0) < 3 ||
        (version >= 0 && link->response[2] != version)) return 0;
    uint8_t idx = link->response[0];
    return idx < 0x80 ? idx : 0;
}

static bool paired(Link *link) {
    uint8_t reg = 0x20 + link->slot - 1;
    if (exchange(link, 0xff, 0x83, 0, &reg, 1) != 16 ||
        link->response[3] != 0x40 || link->response[4] != 0x7c ||
        (link->response[7] & 15) != 1) return false;
    reg += 0x20;
    static const char name[] = "G913 KEYBOARD";
    return exchange(link, 0xff, 0x83, 0, &reg, 1) == 16 &&
           link->response[1] == sizeof(name)-1 &&
           !memcmp(link->response + 2, name, sizeof(name)-1);
}

static bool identity(Link *link, char key[40]) {
    static const uint8_t model[] = {0xb3,0x54,0x40,0x7c,0xc3,0x3e};
    if (!link->identity || query(link, link->identity, 0, 0, 0, 0) != 16 ||
        link->response[6] != 0x0e || memcmp(link->response + 7, model, sizeof model)) return false;
    uint32_t unit;
    memcpy(&unit, link->response + 1, sizeof unit);
    if (unit == 0 || unit == UINT32_MAX) return false;
    // Only a stable, local pseudonym leaves the helper.
    uint8_t bytes[10], hash[CC_SHA256_DIGEST_LENGTH];
    memcpy(bytes, model, sizeof model);
    memcpy(bytes+6, &unit, 4);
    CC_SHA256(bytes, sizeof bytes, hash);
    strcpy(key,"hidpp:");
    for (int i=0; i<16; i++) snprintf(key+6+i*2, 3, "%02x", hash[i]);
    return true;
}

static bool sameKeyboard(Link *link) {
    char actual[40];
    return identity(link,actual) && !strcmp(actual,link->key);
}

static bool allowed(unsigned led) {
    // HID keyboard usage minus 3 (except ISO 50, 100), modifiers, G1–G5 and logo.
    return (led >= 1 && led <= 98 && led != 47 && led != 97) ||
           (led >= 104 && led <= 111) || (led >= 180 && led <= 184) || led == 210;
}

static bool layout(Link *link) {
    for (unsigned page = 0; page < 2; page++) {
        if (query(link, link->leds, 0, 0, page, 0) != 16 ||
            link->response[0] || link->response[1] != page) return false;
        for (unsigned bit = 0; bit < 112; bit++)
            if (allowed(page*112+bit) && !(link->response[2+bit/8] & (1u << (bit%8)))) return false;
    }
    return true;
}

static int control(Link *link) {
    if (!link->rgb || query(link, link->rgb, 5, 0, 0, 0) < 3 || link->response[0] != 0) return -1;
    return link->response[1] | ((int)link->response[2] << 8);
}
static bool onboard(Link *link) {
    return link->profiles && query(link, link->profiles, 2, 0, 0, 0) >= 3 && link->response[0] == 1;
}

// Other software can start while Pulse is running. Never stop a third-party process.
static bool competing(void) {
    int pidBytes = proc_listpids(PROC_ALL_PIDS, 0, NULL, 0);
    if (pidBytes <= 0) return true;
    int capacity = pidBytes + 4096;
    pid_t *pids = calloc(1, capacity);
    if (!pids) return true;
    int n = proc_listpids(PROC_ALL_PIDS, 0, pids, capacity);
    bool conflict = n <= 0 || n >= capacity;
    for (int i = 0; i < n/(int)sizeof(pid_t) && !conflict; i++) {
        char name[128] = {0};
        if (pids[i] <= 0 || proc_name(pids[i], name, sizeof name) <= 0) continue;
        conflict = !strcasecmp(name, "lghub") || !strcasecmp(name, "lghub_agent") ||
                   !strcasecmp(name, "OpenRGB") || !strcasecmp(name, "Solaar") ||
                   !strcasecmp(name, "OpenLogi") || !strcasecmp(name, "PeriHub");
    }
    free(pids);
    return conflict;
}

static const char *probe(Link *link) {
    if (query(link, 0, 1, 0, 0, arc4random_uniform(255)+1) < 3 || link->response[0] < 2) return "asleep";
    uint8_t name = feature(link, 5, -1);
    if (!name || query(link, name, 0, 0, 0, 0) < 3) return "identity";
    const char expected[] = "G913 WIRELESS RGB MECHANICAL GAMING KEYBOARD";
    if (link->response[0] != sizeof(expected)-1) return "identity";
    for (size_t pos=0; pos<sizeof(expected)-1; ) {
        int len = query(link, name, 1, pos, 0, 0);
        if (len < 1) return "identity";
        size_t bytes = sizeof(expected)-1-pos;
        if (bytes > (size_t)len) bytes = (size_t)len;
        if (memcmp(link->response, expected+pos, bytes)) return "identity";
        pos += bytes;
    }
    link->identity = feature(link, 3, -1);
    if (!identity(link, link->key)) return "identity";
    link->rgb = feature(link, 0x8071, 0);
    link->leds = feature(link, 0x8081, 2);
    link->profiles = feature(link, 0x8100, 0);
    if (!link->rgb || !link->leds || !link->profiles ||
        link->rgb == link->leds || link->rgb == link->profiles || link->leds == link->profiles ||
        !layout(link)) return "unsupported";
    if (!onboard(link) || control(link) != 0) return "busy";
    return "ready";
}

static void closeLink(Link *link) {
    IOHIDDeviceUnscheduleFromRunLoop(link->device, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
    IOHIDDeviceClose(link->device, kIOHIDOptionsTypeNone);
    CFRelease(link->device);
    link->device = NULL;
}

// A second G913 or an unavailable receiver makes discovery ambiguous. Stop
// rather than guessing which device an old selection was meant to control.
static const char *discover(Link **found) {
    io_iterator_t iter;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"), &iter))
        return "access";
    io_service_t service;
    unsigned count = 0;
    bool denied = false;
    while ((service = IOIteratorNext(iter))) {
        IOHIDDeviceRef d = IOHIDDeviceCreate(NULL, service);
        IOObjectRelease(service);
        if (!d) continue;
        if (!receiver(d)) { CFRelease(d); continue; }
        if (IOHIDDeviceOpen(d,kIOHIDOptionsTypeNone) != kIOReturnSuccess) {
            denied = true; CFRelease(d); continue;
        }
        Link *link = calloc(1,sizeof(Link));
        if (!link) { IOHIDDeviceClose(d,0); CFRelease(d); denied=true; continue; }
        link->device = d;
        link->tag = arc4random_uniform(15);
        IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
        IOHIDDeviceRegisterInputReportCallback(d, link->buffer, sizeof link->buffer, received, link);
        for (int slot=1; slot<=2; slot++) {
            link->slot = slot;
            if (!paired(link)) continue;
            count++;
            if (count == 1) *found = link;
        }
        if (link != *found) { closeLink(link); free(link); }
    }
    IOObjectRelease(iter);
    if (denied || count != 1) return denied ? "access" : count ? "multiple" : "absent";
    Link *selected = *found;
    for (int slot=1; slot<=2; slot++) {
        selected->slot = slot;
        if (paired(selected)) return probe(selected);
    }
    return "identity";
}

// x8071/5 bit 0 controls RGB. Do not claim power (bit 1), change hardware
// brightness, or write x8100. A lost ACK still requires the cleanup path.
static bool claim(Link *link) {
    if (stopping || competing() || !paired(link) || !sameKeyboard(link) ||
        !onboard(link) || control(link) != 0) return false;
    link->claimed = true;
    if (query(link, link->rgb, 5, 1, 1, 0) < 3) return false;
    link->lastCheck = now();
    return control(link) == 1 && onboard(link);
}

static bool release(Link *link) {
    if (!link || !link->claimed) return true;
    for (int attempt=0; attempt<2; attempt++) {
        if (!sameKeyboard(link)) continue;
        int state = control(link);
        if (state == 1) {
            query(link,link->rgb,5,1,0,0);
            state = control(link);
        }
        if (state == 0 && onboard(link)) { link->claimed=false; return true; }
        if (state > 1) return false;  // never release another controller's mode
    }
    return false;
}

static bool healthy(Link *link) {
    if (!link->claimed || stopping || !sameKeyboard(link)) return false;
    if (now()-link->lastCheck >= 1.0) {
        if (competing() || !onboard(link) || control(link)!=1) return false;
        link->lastCheck = now();
    }
    return true;
}

// Only a full validated frame can enter the encoder. Every report is
// acknowledged before the next one. No persistent frame or zone effects.
typedef struct { uint8_t rgb[211][3]; } Frame;
static bool colorGroup(Link *link, uint8_t data[16]) {
    return exchange(link,link->slot,link->leds,6,data,16) == 16 &&
        !memcmp(data,link->response,4);
}
static bool commitFrame(Link *link) {
    return exchange(link,link->slot,link->leds,7,(uint8_t[16]){0},16) == 16;
}
static bool paint(Link *link, const Frame *frame) {
    if (!healthy(link)) return false;
    uint8_t changed[110], data[16]={0};
    unsigned count=0;
    for (unsigned id=1;id<=210;id++) {
        if (!allowed(id)) continue;
        if (link->initialized && !memcmp(frame->rgb[id],link->colors[id],3)) continue;
        if (count >= sizeof changed) return false;
        changed[count++] = id;
    }
    if (count==0) return true;
    double end=now()+1.6;
    // Collect equal colors in groups of up to 13. Emit the remaining distinct
    // colors four at a time. Never send a partial frame's commit after failure.
    uint8_t small[110];
    unsigned left=0;
    for (unsigned i=0;i<count;i++) {
        uint8_t led=changed[i];
        if (!led) continue;
        unsigned n=0;
        memset(data,0,sizeof data);
        memcpy(data,frame->rgb[led],3);
        for (unsigned j=i;j<count && n<13;j++) {
            if (!changed[j] || memcmp(data,frame->rgb[changed[j]],3)) continue;
            data[3+n++]=changed[j];
            changed[j]=0;
        }
        if (n>=5) {
            if (stopping || now()>end || !colorGroup(link,data)) return false;
        } else { memcpy(small+left,data+3,n); left+=n; }
    }
    for (unsigned i=0;i<left;i+=4) {
        memset(data,0,sizeof data);
        for (unsigned j=0;j<4;j++) {
            if (i+j>=left) { data[4*j]=0xff; break; }
            uint8_t led=small[i+j];
            data[4*j]=led;
            memcpy(data+4*j+1,frame->rgb[led],3);
        }
        if (stopping || now()>end || exchange(link,link->slot,link->leds,1,data,16)!=16) return false;
        for(unsigned j=0;j<4 && i+j<left;j++) if(link->response[j]!=small[i+j])return false;
    }
    if (stopping || now()>end || !commitFrame(link)) return false;
    memcpy(link->colors,frame->rgb,sizeof link->colors);
    link->initialized=true;
    return true;
}

static int digit(char c) {
    if (c>='0' && c<='9') return c-'0';
    if (c>='a' && c<='f') return c-'a'+10;
    return -1;
}

static bool parseFrame(const char *s, Frame *frame) {
    if (strlen(s)!=110*8) return false;
    bool seen[211]={false};
    for (unsigned n=0;n<110;n++) {
        uint8_t item[4];
        for(unsigned i=0;i<4;i++) {
            int a=digit(*s++),b=digit(*s++);
            if(a<0||b<0)return false;
            item[i]=a*16+b;
        }
        if (!allowed(item[0]) || seen[item[0]]) return false;
        seen[item[0]]=true;
        memcpy(frame->rgb[item[0]],item+1,3);
    }
    return true;
}

// One line in flight. EOF, a watchdog expiry or a stop signal returns control
// even if the JavaScript renderer has crashed or is stuck.
static const char *serve(Link *link) {
    char line[900];
    size_t used=0;
    double deadline=now()+5;
    puts("READY");
    while(!stopping) {
        struct pollfd p={.fd=STDIN_FILENO,.events=POLLIN};
        int remaining=(int)((deadline-now())*1000);
        if(remaining<1)return "TIMEOUT";
        int result=poll(&p,1,remaining);
        if(result<0 && errno==EINTR) continue;
        if(result==0)return "TIMEOUT";
        if(result<0)return "ERROR";
        ssize_t len=read(STDIN_FILENO,line+used,sizeof line-1-used);
        if(len==0)break;
        if(len<0)return "ERROR";
        used+=(size_t)len;
        line[used]=0;
        if(!memchr(line,'\n',used)){if(used==sizeof line-1)return "INVALID";continue;}
        if(line[used-1]!='\n'||memchr(line,0,used))return "INVALID";
        line[--used]=0;
        if(!strcmp(line,"STOP"))break;
        if(!strcmp(line,"CHECK")) {
            if(!healthy(link))return "LOST";
        } else {
            Frame frame={0};
            if(!parseFrame(line,&frame))return "INVALID";
            if(!link->claimed && !claim(link))return "BUSY";
            if(!paint(link,&frame))return "FRAME";
        }
        puts("OK");
        used=0;
        deadline=now()+5;
    }
    return "END";
}

static Frame sampleFrame(void) {
    Frame frame={0};
    for(unsigned id=1;id<=210;id++) {
        if(!allowed(id))continue;
        uint8_t *rgb=frame.rgb[id];
        rgb[0]=16; rgb[1]=24; rgb[2]=32;
        if(id>=55 && id<=64){rgb[0]=4;rgb[1]=164;rgb[2]=104;}
        if(id>=80 && id<=96){rgb[0]=96;rgb[1]=48;rgb[2]=160;}
        if(id==210){rgb[0]=4;rgb[1]=64;rgb[2]=64;}
    }
    return frame;
}

// The manual sample and the background worker must not both pass discovery
// before either has claimed the keyboard. The OS releases this lock on exit.
static int exclusiveSession(void) {
    char folder[PATH_MAX],file[PATH_MAX];
    size_t size=confstr(_CS_DARWIN_USER_TEMP_DIR,folder,sizeof folder);
    if(size==0 || size>sizeof folder)return -1;
    int length=snprintf(file,sizeof file,"%s/local.qiushan.CodexPulse.HID.lock",folder);
    if(length<=0 || length>=(int)sizeof file)return -1;
    int fd=open(file,O_CREAT|O_RDWR|O_NOFOLLOW|O_CLOEXEC,0600);
    if(fd>=0 && flock(fd,LOCK_EX|LOCK_NB)<0){close(fd);return -1;}
    return fd;
}

#ifndef PULSE_HID_TEST
int main(int argc,char **argv) {
    const bool stream=argc==3 && !strcmp(argv[1],"stream");
    const bool sample=argc==3 && !strcmp(argv[1],"sample");
    if(!stream && !sample && !(argc==2 && !strcmp(argv[1],"scan")))return 2;
    setbuf(stdout,NULL);
    signal(SIGPIPE,SIG_IGN);
    signal(SIGTERM,stop);signal(SIGINT,stop);signal(SIGHUP,stop);
    int lock=exclusiveSession();
    // Allow a manual sample to finish if a periodic scan overlaps it.
    if(lock<0 && !sample && !stream) {
        for(int retry=0;retry<26 && lock<0 && !stopping;retry++){
            usleep(100000);
            lock=exclusiveSession();
        }
    }
    if(lock<0){
        puts(stream||sample?"REFUSED busy":"{\"state\":\"busy\",\"key\":\"\"}");
        return stream||sample?1:0;
    }
    Link *link=NULL;
    const char *state = competing() ? "conflict" : discover(&link);
    int result=0;
    if(!stream && !sample) {
        printf("{\"state\":\"%s\",\"key\":\"%s\"}\n",state,link?link->key:"");
    } else if(!strcmp(state,"ready") && !strcmp(argv[2],link->key)) {
        const char *reason;
        if(sample) {
            Frame frame=sampleFrame();
            bool sent=claim(link)&&paint(link,&frame);
            if(sent && !stopping)nanosleep(&(struct timespec){.tv_sec=2},NULL);
            reason=sent?"OK":"ERROR";
        } else reason=serve(link);
        bool restored=release(link);
        printf("%s %s\n",restored?"RELEASED":"UNCONFIRMED",reason);
        result=restored && !strcmp(reason,sample?"OK":"END") ? 0:1;
    } else {
        printf("REFUSED %s\n",!strcmp(state,"ready")?"identity":state);
        result=1;
    }
    if(link){closeLink(link);free(link);}
    close(lock);
    return result;
}
#endif
