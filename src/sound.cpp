#include "scene.hpp"
#include <array>
#include <cmath>
#include <vector>

// 車艙內的聲音以兩聲道、48 kHz 浮點 PCM 輸出。位置、速度與儀表轉速沿用攝影機的時間軸。
namespace {
constexpr int rate=48000;
constexpr double tau=6.2831853071795864769;
constexpr int duration=40;
constexpr int warmup=rate;
constexpr int block=120;
constexpr int count=rate*duration+warmup;

struct Source {
    uint32_t state;
    float sample(){
        state^=state<<13;state^=state>>17;state^=state<<5;
        return ((state>>8)*(2.f*0x1p-24f)-1.f)*1.732050808f;
    }
};
// 讓不同頻寬的共振峰在白噪音輸入下有大致相等的均方值。
struct Band {
    float a,b,c,d,p=0,q=0;
    Band(double frequency,double quality){
        double omega=tau*frequency/rate;
        double alpha=sin(omega)/(2*quality);
        a=alpha/(1+alpha);b=2*cos(omega)/(1+alpha);c=(alpha-1)/(alpha+1);
        d=1/sqrt(a);
    }
    float filter(float x){
        float y=a*x+p;
        p=b*y+q;
        q=c*y-a*x;
        return d*y;
    }
};

struct Smooth {
    float v=0,k;
    Smooth(double frequency):k(1-exp(-tau*frequency/rate)){}
    float filter(float x){v+=k*(x-v);return v;}
};
struct Motion {
    float speed,z,rpm,load,open,curve;
    explicit Motion(float t){
        auto f=camera(t,4096,1716,0,0,0,0,0,0);
        speed=f.data.w;
        z=f.vehicle.w;
        rpm=speed*176.4f+32.f*sinf(t*.91f);
        float acc=(distanceAt(t+.46f)+distanceAt(t-.46f)-2*distanceAt(t))/.2116f;
        load=sat(.44f+.37f*acc+3.32f*grade(z));
        open=opening(z);
        curve=bend(z)*126.f;
    }
};

float at(const std::vector<float>& samples,double x){
    int i=int(x);
    return mix(samples[i],samples[i+1],float(x-i));
}
struct Tires {
    Band rumble{58,1.66},tread{122,.97},arch{240,1.91},slap{433,1.46},spray{961,1.14};
    Smooth pavement{1270},soft{1860},deep{246};
    Source local;
    std::vector<float> surface;
    static constexpr int detail=3200;
    explicit Tires(uint32_t seed):local{seed},surface(detail*570){
        for(auto& x:surface)x=local.sample();
    }
    float pressure(double z){
        return at(surface,(z+31)*detail);
    }
    float render(double z,float speed,float bend,float patch){
        // 前後輪沿同一條輪跡依次通過。接地印痕的間隔採 2.72 公尺軸距。
        float a=pressure(z+1.39),b=pressure(z-1.33);
        float treadNoise=a*.684f+b*.577f+local.sample()*.43f;
        float bass=rumble.filter(.72f*a+.62f*b);
        float body=tread.filter(treadNoise);
        float cavity=arch.filter(.92f*treadNoise+.23f*local.sample());
        float grain=slap.filter(treadNoise);
        float air=spray.filter(.68f*treadNoise+.74f*local.sample());
        float low=deep.filter(.51f*bass+.459f*body);
        float high=soft.filter(pavement.filter(.203f*cavity+.153f*grain+.08f*air));
        return speed*(1.f+bend*.056f)*(low*(.69f+.32f*patch)+high*(.44f+.62f*patch));
    }
};
struct Air {
    Source stream;
    Band window{208,.924},wind{580,.81},pillar{1250,1.11},leak{2960,.88};
    Smooth soften{1910},breath{3},hiss{3780};
    explicit Air(uint32_t seed):stream{seed}{}
    float render(float velocity,float gust,float open){
        float noise=stream.sample();
        float turbulence=1+.17f*gust+breath.filter(noise)*3.51f;
        float aero=.106f*window.filter(noise)+.065f*wind.filter(noise)+.036f*pillar.filter(noise);
        float glass=.017f*leak.filter(stream.sample());
        float edge=hiss.filter(soften.filter(aero+glass));
        return velocity*velocity*turbulence*(.78f+.43f*open)*edge;
    }
};
struct Engine {
    double angle=0;
    Source rng{49408875};
    Smooth shake{12},pressure{53},firing{621};
    Band idle{69,1.54},intake{168,2.02},airbox{282,1.9};
    float pulse=0,cylinder=1;
    float render(float rpm,float load){
        // 四行程四缸，每轉兩次點火。各次燃燒壓力略有差異。
        float flutter=shake.filter(rng.sample());
        double next=angle+(rpm/60.)*tau*(1+.047f*flutter)/rate;
        if(floor(next/(tau*.5))!=floor(angle/(tau*.5))){
            cylinder=.99f+.046f*rng.sample()+.056f*cos(.5*next);
            pulse=cylinder;
        }
        angle=next;
        pulse*=.981f;
        float combustion=firing.filter(pulse);
        float vibration=(sin(angle*2)+.294*sin(angle*4-.92)+.153*sin(angle*6+.16)+.076*sin(angle*8-.32)+
                         .164*sin(angle-.29)+.061*sin(2.5*angle+.87))*(.147f+.33f*load);
        float rumble=(.42f+load*.98f)*(combustion-pressure.filter(combustion));
        float n=rng.sample();
        float resonance=.143f*idle.filter(n)+.066f*intake.filter(n)+.044f*airbox.filter(n);
        return vibration*(.91f+.124f*cylinder)+rumble*.57f+resonance*(.55f+.64f*load+.31f*combustion);
    }
};
struct Join {
    double time;
    float level,pan;
};

void writeSound(FILE* file){
    std::vector<Motion> movement;
    for(int i=0;i<count+block;i+=block)movement.emplace_back((i-warmup)/double(rate));
    std::vector<Join> impacts;
    // 兩個車軸經過細小接縫的聲音。以曲線反求撞擊時間，避免變速造成時差。
    for(int i=0;i<13;i++){
        float seam=jointAt(i);
        for(int axle=0;axle<2;axle++){
            float z=seam-(axle? -1.33f:1.39f);
            double t=z/12.2;
            for(int k=0;k<6;k++)t+=(z-distanceAt(t))/12.2;
            float power=(.112f+.98f*hash(i,75))*(axle?.75f:1.f);
            impacts.push_back({t,power,hash(i,664)*1.4f-.7f});
        }
    }
    Tires tires[2]={Tires(6183449),Tires(558411)};
    Air wind[2]={Air(196109),Air(99971)};
    Engine motor;
    Source random{751160};
    Band floor{39,.93},cavity{87,1.88},resin{385,2.1};
    Smooth dc[2]={{24},{24}},bass[2]={{428},{428}},stop[2]={{1840},{1840}};
    std::array<std::array<float,2>,2048> history{};
    double distance=distanceAt(-1.f);
    double peaks=0,squares=0;
    for(int i=0;i<count;i++){
        double t=(i-warmup)/double(rate);
        int j=i/block;
        float u=(i%block)/float(block);
        auto& a=movement[j];auto& b=movement[j+1];
        float speed=mix(a.speed,b.speed,u),v=speed/12.3f;
        float open=mix(a.open,b.open,u),turn=mix(a.curve,b.curve,u);
        float z=mix(a.z,b.z,u);
        distance+=double(speed)/rate;
        float engine=motor.render(mix(a.rpm,b.rpm,u),mix(a.load,b.load,u));
        float patch=.37f+.92f*noise(z*.136f,4.85f)+.31f*noise(z*.693f,39.16f);
        float gust=rough(z*.093f,11.03f)+.45f*rough(z*.27f,1.28f);
        float n=random.sample();
        float common=(.318f*floor.filter(n)+.24f*cavity.filter(n))*(.53f+.414f*patch)*v;
        float body=engine+common;
        float vibration=resin.filter(random.sample());
        float impact[2]={};
        for(auto& hit:impacts){
            float dt=t-hit.time;
            if(dt<0||dt>.271f)continue;
            float envelope=expf(-dt*24.f)*smooth(0,.0038f,dt);
            float knock=hit.level*envelope*(1.42f*sinf(dt*377)+.75f*sinf(dt*631)+
                       .36f*vibration+.178f*n);
            impact[0]+=knock*(1+.42f*hit.pan);
            impact[1]+=knock*(1-.42f*hit.pan);
        }
        std::array<float,2> field{};
        for(int ch=0;ch<2;ch++){
            float tire=tires[ch].render(distance,v,ch?-turn:turn,patch);
            float air=wind[ch].render(v,gust,open);
            float local=tire+air+impact[ch];
            field[ch]=local;
            history[i%2048][ch]=local;
        }
        std::array<float,2> frame;
        for(int ch=0;ch<2;ch++){
            auto echo=[&](int lag,int side){return history[(i+2048-lag)%2048][side];};
            float same=field[ch]+.143f*echo(169+ch*13,ch)-.075f*echo(461-ch*33,ch);
            float far=echo(44+ch*8,1-ch)+.241f*echo(343+ch*35,1-ch)+.122f*echo(582,1-ch);
            float mixdown=.807f*same+.35f*bass[ch].filter(far)+.14f*far+body;
            float signal=stop[ch].filter(mixdown-dc[ch].filter(mixdown));
            frame[ch]=signal*.079f*smooth(0,.205f,t)*smooth(duration,duration-.48f,t);
            peaks=std::max(peaks,fabs(double(frame[ch])));
            squares+=frame[ch]*frame[ch];
        }
        if(i>=warmup&&fwrite(frame.data(),sizeof(float),2,file)!=2)throw 1;
    }
    fprintf(stderr,"48 kHz / stereo / %d samples / peak %.2f dBFS / RMS %.2f dBFS\n",
            count-warmup,20*log10(peaks),10*log10(squares/((count-warmup)*2.)));
}
}
int main(int argc,char** argv){
    if(argc!=2){fprintf(stderr,"Usage: %s output.f32le\n",argv[0]);return 2;}
    FILE* f=fopen(argv[1],"wb");
    if(!f){perror(argv[1]);return 1;}
    try{writeSound(f);}catch(...){fclose(f);return 1;}
    return fclose(f)?1:0;
}
