// Teste no host. Sem JNI, dispositivo ou arquivos de áudio externos.
#include "../engine/Engine.h"
#include <cassert>
#include <cmath>
#include <cstdio>
#include <vector>
#include <unistd.h>
#include "dolby.inc"

// Dolby Digital Plus dentro de M4A: som certo em cada canal, e o mesmo som depois de pular.
static void dolby() {
    FILE* f = tmpfile();
    assert(f);
    fwrite(kDolby, 1, sizeof(kDolby), f);
    fflush(f);
    pm::Engine e;
    auto info = e.openPull(fileno(f));
    fclose(f);
    assert(info && info->codec == "Dolby Digital Plus" && info->channels == 2 && info->sampleRate == 48000 && info->bitrateKbps >= 64 && info->bitrateKbps <= 72);
    const int frames = (int)info->totalFrames;
    assert(frames >= 11000);
    auto readAll = [&](int start) {
        std::vector<float> all, buf(2 * 700);
        assert(e.seekPull(start));
        for (int n; (n = e.readPull(buf.data(), 700)) > 0;) all.insert(all.end(), buf.begin(), buf.begin() + 2 * n);
        assert((int)all.size() == 2 * (frames - start));
        return all;
    };
    const auto all = readAll(0);
    for (int ch = 0; ch < 2; ch++) {
        const double w = 2 * M_PI * (ch ? 500 : 1000) / 48000, amp = ch ? 0.25 : 0.5;
        double s = 0, c = 0, rest = 0;
        const int from = 2000, n = 7200;
        for (int i = 0; i < n; i++) { s += all[2 * (from + i) + ch] * sin(w * i); c += all[2 * (from + i) + ch] * cos(w * i); }
        s *= 2.0 / n; c *= 2.0 / n;
        for (int i = 0; i < n; i++) rest += pow(all[2 * (from + i) + ch] - s * sin(w * i) - c * cos(w * i), 2);
        assert(fabs(hypot(s, c) - amp) < amp * 0.02);
        assert(sqrt(rest / n) < amp * 0.02);
    }
    for (int start : {1, 5000, 1536, frames - 10}) {
        const auto part = readAll(start);
        for (size_t i = 0; i < part.size(); i++) assert(part[i] == all[2 * start + i]);
    }
    puts("Dolby Digital Plus: som, taxa e pulo OK");
}

int main() {
    dolby();
    auto* f = tmpfile();
    assert(f);
    constexpr int frames = 19013;
    auto word = [&](unsigned v, int bytes) {
        for (int i=0;i<bytes;i++) fputc((v>>(8*i))&255,f);
    };
    fwrite("RIFF",1,4,f); word(36+frames*4,4); fwrite("WAVEfmt ",1,8,f);
    word(16,4); word(1,2); word(2,2); word(44100,4); word(44100*4,4);
    word(4,2); word(16,2); fwrite("data",1,4,f); word(frames*4,4);
    auto value = [](int i){return int16_t(197u * i + 43);};
    for(int i=0;i<2*frames;i++) word(uint16_t(value(i)),2);
    fflush(f);
    pm::Engine e;
    auto info = e.openPull(fileno(f));
    assert(info && info->channels==2 && info->sampleRate==44100 && info->totalFrames==frames);
    fclose(f); // o motor precisa ter duplicado o fd
    std::vector<float> buf(8192);
    for(int start : {0, 18999, 1024, 9033, 0}) {
        assert(e.seekPull(start));
        int pos=start;
        while(pos<frames) {
            int n=e.readPull(buf.data(),pos%2?4096:713);
            assert(n>0 && pos+n<=frames);
            for(int i=0;i<2*n;i++) assert(buf[i]==value(pos*2+i)/32768.f);
            pos+=n;
        }
        assert(e.readPull(buf.data(),1)==0);
    }
    puts("Lume pull: PCM, fd, seek, ring and EOF OK");
}
