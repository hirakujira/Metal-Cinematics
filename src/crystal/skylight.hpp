// 日照投影的座標原點在洞內。SUN 指向洞外的太陽，其餘方向用於天光積分。
#ifdef __METAL_VERSION__
#include <metal_stdlib>
#define SKY_VECTOR constant metal::float3
#else
#define SKY_VECTOR inline constexpr V
#endif
SKY_VECTOR SKYLIGHT={-18.61225061f,25.28977268f,85.09871362f};
SKY_VECTOR SUN={-0.68356576f,0.68474881f,0.25269928f};
SKY_VECTOR EDGE_RAY={-0.67124491f,0.64596131f,0.36354403f};
SKY_VECTOR WEST_RIM={-0.61520680f,0.76555192f,0.18828395f};
SKY_VECTOR EAST_RIM={-0.77426523f,0.61648444f,0.14303942f};
// 主晶表面兩處鏡面反射點，供三視圖沿日光方向剖切。
SKY_VECTOR LOW_CHIP={-1.431133f,9.284509f,76.742688f};
SKY_VECTOR HIGH_CHIP={.477960f,14.472816f,77.141207f};
// 沿主軸到達洞口參考截面的距離。
inline float rimDepth(){return 19.f;}
// 平行光由頂板上方出發。沿主光軸計算有向距離。
inline float skylightDepth(){return 81.f;}
// 晶體與岩面的遮蔽共用日輪的角半徑。
inline float solarRadius(){return .00465f;}
// 湖後的三條盲洞用於視差和遮蔽，末端由岩層封閉。
SKY_VECTOR LOW_GAP={6.33f,22.63f,121.37f};
SKY_VECTOR HIGH_GAP={22.97f,38.76f,115.87f};
SKY_VECTOR FAR_GAP={31.13f,30.72f,111.45f};
#undef SKY_VECTOR
