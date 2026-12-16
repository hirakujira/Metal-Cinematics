RENDERER := src/alpenglow/main.mm src/alpenglow/cabin.cpp src/alpenglow/landscape.cpp src/alpenglow/wind.cpp

.PHONY: alpenglow preview sound master deliver check
alpenglow: build/alpenglow build/ambience build/check

build/alpenglow: $(RENDERER) src/alpenglow/dials.hpp src/alpenglow/scene.hpp src/common/math.hpp
	mkdir -p build
	$(CXX) $(CXXFLAGS) -fobjc-arc $(RENDERER) $(FRAMEWORKS) -o $@

build/ambience: src/alpenglow/sound.cpp src/alpenglow/scene.hpp src/common/math.hpp
	mkdir -p build
	$(CXX) $(CXXFLAGS) src/alpenglow/sound.cpp -o $@

preview: build/alpenglow
	mkdir -p work
	prefix=work/preview-$$(shasum -a 256 src/alpenglow/* src/common/math.hpp assets/alpenglow/*.png | shasum -a 256 | cut -c 1-12) && \
	build/alpenglow "$$prefix" 2048 1152 48 0 1 1 64 && \
	ffmpeg -v error -y -f rawvideo -pixel_format rgba64le -video_size 2048x1152 -i "$$prefix.0000.rgba" -frames:v 1 -pix_fmt rgb24 work/preview.png

sound: output/Alpenglow-Ambience.wav
output/Alpenglow-Ambience.wav: build/ambience
	mkdir -p output work
	build/ambience work/sound.f32le
	ffmpeg -v error -y -f f32le -ar 48000 -ac 2 -i work/sound.f32le -af 'aresample=osf=s32:dither_method=triangular:output_sample_bits=24' -c:a pcm_s24le -metadata title='Alpenglow — Cabin Ambience' output/ambience.part.wav
	mv -f output/ambience.part.wav $@

master: build/alpenglow assets/alpenglow/samples.txt
	build/alpenglow work/uhd/f 4096 2304 720 0 2400 1 1536 1 @assets/alpenglow/samples.txt

deliver: sound
	scripts/alpenglow/encode.zsh 4k
	scripts/alpenglow/encode.zsh scope
	scripts/alpenglow/encode.zsh avc
	scripts/alpenglow/encode.zsh edit

check: build/check
	scripts/alpenglow/check.zsh
