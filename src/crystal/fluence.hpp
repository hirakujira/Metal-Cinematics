// 主晶的光通量體素在局部晶軸上排列，長度單位是晶根半徑。
// 兩端及側邊保留空白，避免濾波時在凹陷的外殼留下亮線。
enum {
    volumeRate=60, volumeWidth=144, volumeHeight=384, volumeBase=16,
    volumeCount=volumeWidth*volumeHeight*volumeWidth
};
