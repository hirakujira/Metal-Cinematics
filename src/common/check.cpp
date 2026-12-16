#include <cstdint>
#include <cstdio>
#include <cmath>
#include <cstring>
#include <cstdlib>
#include <vector>
#include <algorithm>
using namespace std;
int main(int argc,char**argv){
    bool global=argc==5&&!strcmp(argv[4],"--global");
    if(argc!=4&&!global){fprintf(stderr,"Usage: %s width height expectedFrames [--global] < frames.gray\n",argv[0]);return 2;}
    int w=atoi(argv[1]),h=atoi(argv[2]),k=0,expected=atoi(argv[3]);
    if(w<64||h<64||w>8192||h>8192||expected<1)return 2;
    vector<uint8_t> a(w*h),b(w*h),c(w*h);
    fprintf(stdout,"frame,mean,dmean,absDelta,accel,black,white%s\n",global?"":",road,cabin,sky,trees,sun");
    // 逐格檢查亮度、平均絕對差與二階差分，另記錄幾個容易受遮蔽影響的小區域。
    double prev=0,worst=0,minimum=255;
    int worstFrame=0,frozen=0,empty=0;
    size_t bytes=0;
    while((bytes=fread(a.data(),1,a.size(),stdin))==a.size()){
        double total=0,diff=0,diff2=0,black=0,white=0;
        for(int i=0;i<int(a.size());i++){
            total+=a[i];
            diff+=abs(a[i]-b[i]);
            diff2+=abs(a[i]+c[i]-2*b[i]);
            if(a[i]<5)black++;
            if(a[i]>250)white++;
        }
        auto rect=[&](double x,double y,double dx,double dy){
            int n=0;
            double z=0;
            for(int i=int(y*h);i<(y+dy)*h;i++)for(int j=int(x*w);j<(x+dx)*w;j++){z+=a[i*w+j];n++;}
            return z/n;
        };
        double n=w*h;total/=n;
        fprintf(stdout,"%d,%.4f,%.4f,%.4f,%.4f,%.5f,%.5f",
              k,total,k?total-prev:0,k?diff/n:0,k>1?diff2/n:0,black/n,white/n);
        if(!global)fprintf(stdout,",%.4f,%.4f,%.4f,%.4f,%.4f",
              rect(.34,.664,.35,.071),rect(.247,.929,.47,.067),rect(.361,.042,.27,.109),
              rect(.69,.26,.26,.38),rect(.085,.21,.344,.23));
        putchar('\n');
        if(k){
            if(abs(total-prev)>worst){worst=abs(total-prev);worstFrame=k;}
            minimum=min(minimum,diff/n);
            if(diff<.01*n)frozen++;
        }
        if(black>.991*n||white>.991*n)empty++;
        prev=total;b.swap(c);b.swap(a);k++;
    }
    fprintf(stderr,"%d frames, %d blank, %d repeats, max mean jump %.3f at %d, min change %.3f\n",
            k,empty,frozen,worst,worstFrame,minimum);
    if(bytes||ferror(stdin)||k!=expected||empty||frozen)return 1;
    return 0;
}
