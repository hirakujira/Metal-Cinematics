CXX := clang++
CXXFLAGS := -O3 -std=c++20 -Wall -Wextra
FRAMEWORKS := -framework Foundation -framework Metal -framework ImageIO -framework CoreGraphics -framework CoreText
RENDERER := src/main.mm src/cabin.cpp src/landscape.cpp src/wind.cpp

.PHONY: all preview sound master deliver check
all: build/alpenglow build/ambience build/check

build/alpenglow: $(RENDERER) src/dials.hpp src/scene.hpp
	mkdir -p build
	$(CXX) $(CXXFLAGS) -fobjc-arc $(RENDERER) $(FRAMEWORKS) -o $@

build/ambience: src/sound.cpp src/scene.hpp
	mkdir -p build
	$(CXX) $(CXXFLAGS) src/sound.cpp -o $@

build/check: src/check.cpp
	mkdir -p build
	$(CXX) $(CXXFLAGS) src/check.cpp -o $@

preview: build/alpenglow
	mkdir -p work
	prefix=work/preview-$$(shasum -a 256 src/* assets/*.png | shasum -a 256 | cut -c 1-12) && \
	build/alpenglow "$$prefix" 2048 1152 48 0 1 1 64 && \
	ffmpeg -v error -y -f rawvideo -pixel_format rgba64le -video_size 2048x1152 -i "$$prefix.0000.rgba" -frames:v 1 -pix_fmt rgb24 work/preview.png

sound: output/Alpenglow-Ambience.wav
output/Alpenglow-Ambience.wav: build/ambience
	mkdir -p output work
	build/ambience work/sound.f32le
	ffmpeg -v error -y -f f32le -ar 48000 -ac 2 -i work/sound.f32le -af 'aresample=osf=s32:dither_method=triangular:output_sample_bits=24' -c:a pcm_s24le -metadata title='Alpenglow — Cabin Ambience' output/ambience.part.wav
	mv -f output/ambience.part.wav $@

master: build/alpenglow assets/samples.txt
	build/alpenglow work/uhd/f 4096 2304 720 0 2400 1 1536 1 @assets/samples.txt

deliver: sound
	scripts/encode.zsh 4k
	scripts/encode.zsh scope
	scripts/encode.zsh avc
	scripts/encode.zsh edit

check: build/check
	scripts/check.zsh
