#pragma once
#include <random>
#include <vector>

namespace grotto::music {
constexpr int sampleRate=48000;
struct Frame { float l=0,r=0; };
void compose(std::vector<Frame>& out,const std::mt19937& phases);
} // namespace grotto::music
