// Native protocol tests never open a device. Intercept the sole outbound
// primitive and feed simulated receiver responses through the real parser.
#include <assert.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/hid/IOHIDLib.h>
#include <libproc.h>
static IOReturn mockReport(IOHIDDeviceRef,IOHIDReportType,CFIndex,const uint8_t *,CFIndex);
static int mockPids(uint32_t type, uint32_t info, void *buffer, int size) {
    (void)type;(void)info;(void)buffer;(void)size;
    return sizeof(pid_t);
}
#define proc_listpids mockPids
#define IOHIDDeviceSetReport mockReport
#define PULSE_HID_TEST
#include "../macos/PulseHID.c"

static Link linkState;
static int owner,profile=1,wrongUnit,commits,packets,failAt,claims,releases;
static int failClaim, wrongName, wrongKind, missingBit, badSoftware;
static uint8_t painted[211][3];

static IOReturn mockReport(IOHIDDeviceRef dev,IOHIDReportType type,CFIndex rid,const uint8_t *q,CFIndex n) {
    (void)dev;
    assert(type==kIOHIDReportTypeOutput && rid==q[0]);
    assert((n==7&&rid==16)||(n==20&&rid==17));
    uint8_t msg[20]={17,q[1],q[2],q[3]},*data=msg+4;
    unsigned fn=q[3]>>4;
    if(q[1]==255) {
        assert(q[2]==0x83 && q[3]==0xb5);
        data[0]=q[4];
        if(q[4]==0x20){data[3]=0x40;data[4]=0x7c;data[7]=wrongKind?2:1;}
        else {assert(q[4]==0x40);data[1]=13;memcpy(data+2,wrongName?"G915 KEYBOARD":"G913 KEYBOARD",13);}
    } else {
        assert(q[1]==1 && (q[3]&15)>0);
        if(q[2]==0 && fn==1){data[0]=4;data[1]=2;data[2]=q[6];}
        else if(q[2]==0 && fn==0){
            switch(q[4]*256+q[5]){
                case 3:data[0]=2;break;
                case 5:data[0]=4;break;
                case 0x8071:data[0]=10;break;
                case 0x8081:data[0]=11;data[2]=badSoftware?9:2;break;
                case 0x8100:data[0]=21;break;
                default:assert(0);
            }
        } else if(q[2]==4){
            const char *name="G913 WIRELESS RGB MECHANICAL GAMING KEYBOARD";
            if(fn==0)data[0]=strlen(name);
            else {assert(fn==1);size_t left=strlen(name)-q[4];memcpy(data,name+q[4],left>16?16:left);}
        } else if(q[2]==2){
            assert(fn==0);
            const uint8_t model[]={0xb3,0x54,0x40,0x7c,0xc3,0x3e};
            memcpy(data+7,model,6);data[6]=14;data[1]=1+wrongUnit;
        } else if(q[2]==21){
            assert(fn==2 && q[4]==0);data[0]=profile;
        } else if(q[2]==10){
            assert(fn==5 && q[6]==0);
            if(q[4]){
                assert(q[4]==1 && q[5]<=1);
                owner=q[5];
                if(owner){claims++;if(failClaim)return kIOReturnError;}else releases++;
            }
            data[0]=q[4];data[1]=owner;
        } else {
            assert(q[2]==11);
            if(fn==0){
                assert(q[4]==0&&q[5]<2);
                data[1]=q[5];memset(data+2,255,14);if(missingBit)data[2]=0;
            } else if(fn==7){
                assert(n==20 && owner==1);
                for(int i=4;i<20;i++)assert(!q[i]);
                commits++;
            } else {
                assert((fn==6||fn==1) && n==20 && owner==1);
                if(++packets==failAt)return kIOReturnError;
                if(fn==6){
                    memcpy(data,q+4,4);
                    for(int i=7;i<20&&q[i];i++){
                        assert(allowed(q[i]));memcpy(painted[q[i]],q+4,3);
                    }
                } else {
                    for(int j=0;j<4;j++){
                        const uint8_t *entry=q+4+4*j;
                        data[j]=entry[0];if(entry[0]==255)break;
                        assert(allowed(entry[0]));memcpy(painted[entry[0]],entry+1,3);
                    }
                }
            }
        }
    }
    received(&linkState,0,NULL,kIOHIDReportTypeInput,17,msg,sizeof msg);
    return 0;
}

int main(void) {
    Link *link=&linkState;
    link->slot=1;
    wrongKind=1;assert(!paired(link));wrongKind=0;
    wrongName=1;assert(!paired(link));wrongName=0;
    assert(paired(link) && !strcmp(probe(link),"ready"));
    missingBit=1;assert(!strcmp(probe(link),"unsupported"));missingBit=0;
    badSoftware=1;assert(!strcmp(probe(link),"unsupported"));badSoftware=0;
    assert(!strcmp(probe(link),"ready"));
    owner=3;assert(!claim(link));owner=0;
    profile=2;assert(!claim(link));profile=1;
    wrongUnit=1;assert(!claim(link));wrongUnit=0;
    assert(!claims && !packets);
    failClaim=1;assert(!claim(link));assert(release(link)&&owner==0&&releases==1);failClaim=0;
    assert(claim(link)&&owner==1);
    Frame frame=sampleFrame();
    assert(paint(link,&frame)&&commits==1);
    assert(!memcmp(painted,frame.rgb,sizeof painted));
    int first=packets;assert(paint(link,&frame)&&packets==first&&commits==1);
    for(int i=1;i<=210;i++)if(allowed(i))frame.rgb[i][0]=i;
    failAt=packets+3;
    assert(!paint(link,&frame)&&commits==1);
    failAt=0;assert(paint(link,&frame)&&commits==2);
    assert(!memcmp(painted,frame.rgb,sizeof painted));
    wrongUnit=1;assert(!paint(link,&frame)&&!release(link)&&owner==1);
    wrongUnit=0;assert(release(link)&&owner==0);
    assert(claim(link));owner=3;assert(!release(link)&&owner==3);
    char wire[881]={0};unsigned used=0;
    for(unsigned i=0;i<=210;i++)if(allowed(i)){snprintf(wire+used,9,"%02x010203",i);used+=8;}
    assert(used==880&&parseFrame(wire,&frame));
    wire[0]='x';assert(!parseFrame(wire,&frame));
    wire[0]='0';wire[1]='0';assert(!parseFrame(wire,&frame));
    wire[1]='2';assert(!parseFrame(wire,&frame));
    assert(!parseFrame("STOP",&frame));
    puts("PASS: G913 identity, 110 LED map, no profile writes, RGB-only ownership, lost ACK, interrupted frame, mismatched device, recovery");
    return 0;
}
