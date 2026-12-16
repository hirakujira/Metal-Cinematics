// 洞頂滴水。時間以淺池的 120 Hz 時間步長記錄，振波、水摩擦與小氣泡共用落點。
struct RoofDrop {int tick;float x,z,r;};
enum { roofDropCount=12 };
inline RoofDrop roofDrop(int index){
    constexpr RoofDrop beads[]={
        {507,-.049f,1.282f,.00181f},{559,.073f,1.455f,.00214f},{615,.346f,1.789f,.00173f},
        {639,.131f,1.673f,.00233f},{646,-.049f,1.75f,.00214f},{651,.336f,1.579f,.00218f},
        {654,.245f,1.713f,.0014f},{661,.072f,1.631f,.00183f},{687,.418f,1.966f,.00146f},
        {724,.169f,2.119f,.00179f},{773,-.071f,2.361f,.00207f},{815,-.152f,2.56f,.00161f}
    };
    return beads[index];
}
// 近瀑的水珠索引與水霧體積共用原點和公尺比例。
enum { binX=56, binY=36, binZ=38, foamX=224, foamY=64, foamZ=152 };
inline float cellWidth(){return .16f;}
inline float mistWidth(){return .04f;}
inline float sprayOriginX(){return 3.f;}
inline float sprayOriginZ(){return 28.8f;}

// 近瀑下方的含氣白水以 2 公分體素表示，水面以上保留 2.24 公尺。
enum { airX=400, airY=112, airZ=208 };
inline float bubbleCell(){return .02f;}
inline float airOriginX(){return 3.54f;}
inline float airOriginZ(){return 30.12f;}

// 球形防水罩採經緯度參數化。光心落在球心，乾燥的罩面不偏折視線。
enum { portWidth=864,portHeight=648,portDensity=360 };
inline float portRadius(){return .079f;}
inline bool nearCurtain(float y,float z){return z>26.f&&z<44.f&&y<4.f;}

// 西岸溢口和東岸最遠一道瀑布都落在湖面網格以內。
inline float lakeFieldX(){return -31.96f;}
inline float lakeFieldZ(){return 35.f;}
inline float lakeFieldSize(){return 91.52f;}

// C++ 產生的岩唇和 Metal 積分的水簾必須沿著同一條曲線。
inline float shoreX(){return 14.1f;}
inline float shoreZ(){return 109.2f;}
inline float alongX(){return .7592566f;}
inline float alongZ(){return -.6507914f;}
inline float terrace(float a,float b,float x){
    float u=(x-a)/(b-a);
    return u<=0.f?0.f:u>=1.f?1.f:u*u*(3.f-2.f*u);
}
// 水量較大的溢流口後退成凹灣，承水池也隨同一條斷層後退。
inline float recess(float s){
    return .61f+3.79f*terrace(8.13f,22.06f,s)+1.63f*terrace(30.38f,35.31f,s)-6.24f*terrace(40.54f,51.38f,s);
}
inline float lipHeight(float s){
    float y=4.35f+5.61f*terrace(-11.f,-5.f,s)+1.89f*terrace(-.47f,3.46f,s);
    y+=2.51f*terrace(7.29f,9.11f,s)+2.62f*terrace(15.2f,16.58f,s);
    y+=2.73f*terrace(20.86f,22.74f,s)+.73f*terrace(23.26f,24.8f,s);
    y+=1.39f*terrace(31.24f,33.48f,s)-1.63f*terrace(39.18f,41.27f,s);
    y+=1.47f*terrace(43.44f,44.86f,s)-2.31f*terrace(47.42f,48.49f,s);
    y+=3.73f*terrace(55.91f,57.48f,s);
    y-=2.13f*terrace(-11.1f,-7.2f,s)*(1.f-terrace(3.57f,11.46f,s));
    y+=.59f*terrace(14.71f,17.92f,s)-.373f*terrace(22.84f,24.73f,s);
    return y+.167f*sin(.364f*s-.7f)+.094f*sin(.71f*s-.13f);
}
inline float lipOffset(float s){
    float step=3.47f*terrace(29.f,37.f,s)-1.61f*terrace(38.f,43.f,s)+1.98f*terrace(54.6f,59.3f,s);
    return 1.41f*sin(.198f*s+.84f)+.454f*sin(.47f*s-.69f)+.151f*sin(.82f*s+.17f)-step-recess(s);
}

// 流出岩口的水隨高度加速，液柱軌跡與岸邊碰撞使用同一組初速和公尺座標。
inline float sillHeight(float x){
    return 5.11f+.22f*sin(1.74f*x)+.094f*sin(4.36f*x+.715f);
}
inline float sillZ(float x){
    return 31.86f+.143f*sin(1.18f*x+.48f)+.069f*sin(3.29f*x-.09f);
}
inline float weir(float x,float center,float invWidth){
    float a=(x-center)*invWidth;
    return 1.f/(1.f+a*a*a*a);
}
// 水在岩唇前先聚成不同寬度的湧流。相鄰水股帶著不同週期的壓力波，
// 水膜、撞擊質點、霧場都用同一個離岩時間取樣，不在下游重新捲動形狀。
inline float surgeAtLip(float x,float release){
    float broad=sin(x*4.423f+release*7.38f+.967f*sin(x*1.374f-release*5.193f));
    float shortWave=sin(8.736f*x-12.673f*release+.987f*broad);
    float q=.51f+.33f*broad+.185f*shortWave+.117f*sin(x*7.31f+16.137f*release);
    return terrace(.044f,.956f,q);
}
inline float narrowSill(float x){return weir(x,7.48f,3.1f);}
inline float discharge(float x,float time){
    float s=x+.051f*sin(4.78f*x+1.41f*time)+.033f*sin(1.71f*x-3.41f*time);
    float flux=.024f+.69f*weir(s,4.18f,2.27f)+.26f*weir(s,5.06f,11.41f);
    flux+=.74f*weir(s,5.78f,2.82f)+.43f*weir(s,6.48f,9.36f)+.22f*weir(s,6.78f,13.6f);
    flux+=1.01f*weir(s,7.53f,2.16f)+.43f*weir(s,8.28f,12.16f);
    flux+=.92f*weir(s,8.91f,3.73f)+.41f*weir(s,9.43f,8.13f)+.89f*weir(s,10.44f,1.92f);
    flux+=.56f*weir(s,11.52f,2.36f);
    // 岩唇的兩道高脊將中央的水舌分開，沿下落時刻傳遞到三層水膜與飛沫。
    float split=weir(s,7.137f,7.61f)+.973f*weir(s,7.614f,7.887f);
    flux*=1.f-.952f*split+.217f*weir(s,7.37f,9.17f)+.137f*weir(s,7.89f,9.41f);
    float surge=surgeAtLip(x,time);
    // 窄溝限制瞬間流量。主岩唇外側的寬水舌仍會隨湧流脹縮。
    float head=1.f+(.69f*surge-.34f)*(1.f-.93f*narrowSill(x));
    return flux*head*(.86f+.123f*sin(4.31f*x+1.78f*time)+.081f*sin(10.74f*x-4.6f*time));
}
inline float spillSpeed(float x,float time){
    return .816f+.389f*discharge(x,time)+.124f*sin(2.29f*x+1.75f*time);
}
inline float spillAge(float head){
    return (sqrt(.16f+19.6133f*head)-.4f)/9.80665f;
}
// 左側有一座小型承水池。上游兩股水在池面濺開，再從外緣的三處缺口溢流。
enum { streamCount=15,lowerCount=3,feedCount=2 };
inline bool lowerLip(int i){return i<lowerCount;}
// 每個溢流口保留兩秒的座標，負值是越過池緣之前的水面。
inline float lipTime(int i,float age){return float(2*i)+.5f+age;}
inline int lipId(float parameter){return int(parameter*.5f);}
inline float lipAge(float parameter){return parameter-lipTime(lipId(parameter),0.f);}
inline bool feedsBasin(int i){return i>=lowerCount&&i<lowerCount+feedCount;}
// 所有階段共用同一份池緣座標。Metal 用唯讀常數記憶體，避免在
// 每條光線的臨時陣列中拷貝整張表，特別是每個像素索引不同的水膜。
struct Spillway {float position,width;};
#ifdef __METAL_VERSION__
constant
#else
inline constexpr
#endif
Spillway spillways[streamCount]={
    {10.56f,.164f},{13.731f,.216f},{14.34f,.112f},{12.86f,.194f},{13.53f,.326f},
    {18.89f,.618f},{20.24f,.123f},{26.91f,1.632f},{29.09f,.137f},{37.06f,.144f},
    {38.83f,.721f},{43.37f,.117f},{49.46f,.116f},{51.94f,2.031f},{54.46f,.287f}
};
inline float distLip(int i){return spillways[i].position;}
inline float distWidth(int i){return spillways[i].width;}
inline float basinHeight(float s){
    return 3.07f+.082f*sin(2.38f*s)+.034f*sin(4.71f*s);
}
inline float basinEdge(float s){
    return 4.21f+.72f*sin(.92f*s+.84f)+.34f*sin(1.72f*s+.619f)+.073f*sin(5.218f*s)-recess(s);
}
inline float fallLip(int i,float s){
    return lowerLip(i)?basinEdge(s):lipOffset(s);
}
inline float fallHead(int i,float s){
    return .06f+(lowerLip(i)?basinHeight(s):lipHeight(s));
}
inline float fallBottom(int i){
    return feedsBasin(i)?3.098f:0.f;
}
// 同一股水在岩緣的分流位置對水量、水平速度和入水點都有影響。
// 陡峭的缺口形成持續的水筋，流量脈動則按離開池緣的時間傳播。
// 寬溢口被鈣華肋分成幾條主槽。流量低的鞍部會透出岩壁，
// 漲水時才短暫接成完整水膜。下游水舌和落點的衝量沿用此通量。
inline float lipChannel(float s,float width){
    float notch=weir(s,27.37f,4.23f)+.74f*weir(s,25.91f,8.47f);
    notch+=.94f*weir(s,51.286f,3.06f)+.81f*weir(s,53.18f,6.73f);
    notch+=.71f*weir(s,38.57f,7.27f)+.52f*weir(s,19.17f,9.13f);
    return 1.f-.928f*notch*terrace(.271f,.619f,width);
}
inline float distalFlux(float s,float birth,float width){
    float c=.19f*sin(1.83f*s+.71f*birth)+.16f*sin(6.94f*s-1.99f*birth);
    float pulse=.12f*sin(5.47f*birth+1.31f*s)+.11f*sin(14.63f*birth+.77f*s);
    float groove=.25f*sin(5.34f*s+.27f*sin(8.1f*s))+.192f*sin(12.81f*s+.53f)+.081f*sin(27.44f*s);
    float strength=.63f+groove+c*(.51f+.49f*width/(width+.63f))+pulse;
    float channel=lipChannel(s,width);
    float ebb=sin(5.26f*birth+1.37f*s+.273f*sin(9.78f*birth-.619f*s));
    float overtop=terrace(.53f,.966f,ebb);
    float depth=channel+(1.f-channel)*(.08f+.61f*overtop);
    return .13f+1.39f*terrace(-.21f,1.36f,strength+.18f*ebb)*depth;
}
inline float distalSpeed(float s,float time,float width){
    float speed=.611f+.84f*width/(width+.874f);
    float ripple=sin(s*8.3f+time*4.17f)*sin(s*2.51f-time*14.7f);
    float flux=distalFlux(s,time,width);
    return speed+.183f*flux+.231f*sin(1.71f*s+2.73f*time)+.074f*sin(4.71f*s-1.33f*time)+.063f*ripple;
}
inline float flightTime(int i,float s){
    return spillAge(fallHead(i,s)-fallBottom(i));
}
// 同一團飛沫由出水時刻推到承水面，供水霧和水波使用。
inline float impactOffset(int i,float s,float time){
    float age=flightTime(i,s);
    return fallLip(i,s)+age*distalSpeed(s,time-age,distWidth(i));
}
