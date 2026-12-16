// 近攝時柱面鏡組的橫向像場向遠處彎曲。使用屈光度插值，
// x 為片門中心到左右緣的相對座標。
inline float focusPower(float distance,float field,float x){
    float r=x*x;
    return (1.f-field*r*(.21f+.79f*r))/distance;
}
