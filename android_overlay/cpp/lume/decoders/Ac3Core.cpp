#include "Ac3Core.h"
#include <algorithm>
#include <cmath>
#include <cstring>

namespace pm {

namespace {
#include "ac3_tables.inc"

constexpr int kSlowDecay[] = {0x0f, 0x11, 0x13, 0x15}, kFastDecay[] = {0x3f, 0x53, 0x67, 0x7b};
constexpr int kSlowGain[] = {0x540, 0x4d8, 0x478, 0x410}, kKnee[] = {0, 0x700, 0x900, 0xb00};
constexpr int kFloor[] = {0x2f0, 0x2b0, 0x270, 0x230, 0x1f0, 0x170, 0x0f0, -2048};
constexpr uint8_t kBand[51] = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
    26, 27, 28, 31, 34, 37, 40, 43, 46, 49, 55, 61, 67, 73, 79, 85, 97, 109, 121, 133, 157, 181, 205, 229, 253};
constexpr uint8_t kEcplStart[23] = {13, 19, 25, 31, 37, 49, 61, 73, 85, 97, 109, 121, 133, 145, 157, 169, 181, 193, 205, 217, 229, 241, 253};
constexpr uint8_t kCplJoin[18] = {0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 1, 0, 1, 1, 1, 1, 1};
constexpr uint8_t kEcplJoin[22] = {0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 1, 0, 1, 1, 1, 0, 1, 1, 1};
constexpr uint8_t kSpxJoin[17] = {0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1};
constexpr uint8_t kFull[8] = {2, 1, 2, 3, 3, 4, 4, 5};
constexpr int kRate[3] = {48000, 44100, 32000};

struct BandOf {
    uint8_t v[253];
    BandOf() { for (int b = 0; b < 50; b++) for (int i = kBand[b]; i < kBand[b + 1]; i++) v[i] = (uint8_t)b; }
};
const BandOf bandOf;

inline int spxBin(int band) { return 25 + 12 * band; }

double bessel0(double x) {
    double sum = 1, term = 1;
    for (int k = 1; k < 60; k++) { term *= x / (2 * k) * (x / (2 * k)); sum += term; }
    return sum;
}

int lowComp(int a, int b0, int b1, int bin) {
    if (bin >= 20) return std::max(0, a - 128);
    if (b0 + 256 == b1) return bin < 7 ? 384 : 320;
    return b0 > b1 ? std::max(0, a - 64) : a;
}
} // namespace

Ac3Core::Ac3Core() {
    // Janela de Kaiser-Bessel com alfa 5 (a da tabela 6.33, sem arredondar).
    double all = 0, sum = 0, w[257];
    for (int i = 0; i <= 256; i++) { const double r = i / 128.0 - 1; w[i] = bessel0(5 * M_PI * std::sqrt(1 - r * r)); all += w[i]; }
    for (int i = 0; i < 256; i++) { sum += w[i]; window_[i] = (float)std::sqrt(sum / all); }
    long_.init(512, -2.0);
    shorts_.init(256, -2.0);
}

void Ac3Core::reset() { memset(delay_, 0, sizeof(delay_)); }

float Ac3Core::dither() {
    noise_ ^= noise_ << 13; noise_ ^= noise_ >> 17; noise_ ^= noise_ << 5;
    return (float)(int32_t)noise_ * (0.70710678f / 2147483648.f);
}

bool Ac3Core::header(const uint8_t* d, size_t n, Header& h) {
    if (n < 8 || d[0] != 0x0B || d[1] != 0x77) return false;
    h = Header();
    h.bsid = d[5] >> 3;
    h.enhanced = h.bsid > 10;
    if (h.bsid > 16 || h.bsid == 9 || h.bsid == 10) return false;
    BitBuf b(d, n);
    b.skip(16);
    if (h.enhanced) {
        h.type = b.get(2); h.stream = b.get(3); h.size = 2 * ((int)b.get(11) + 1);
        h.rateCode = b.get(2);
        const int blocks = b.get(2);
        h.blocks = blocks == 3 ? 6 : blocks + 1;
        h.mode = b.get(3); h.lfe = b.get1();
        if (h.type == 3) return false;
    } else {
        b.skip(16);
        h.rateCode = b.get(2);
        b.skip(6 + 8);
        h.mode = b.get(3);
        if ((h.mode & 1) && h.mode != 1) b.skip(2);
        if (h.mode & 4) b.skip(2);
        if (h.mode == 2) b.skip(2);
        h.lfe = b.get1();
    }
    if (h.rateCode == 3) return false;
    h.rate = kRate[h.rateCode];
    return true;
}

void Ac3Core::decode(const uint8_t* d, size_t n, int channels, int frames, uint32_t seed, float* out) {
    std::fill(out, out + (size_t)frames * channels, 0.f);
    noise_ = (seed + 1) * 2654435761u | 1;
    int done = 0;
    Header h;
    while (done < frames && header(d, n, h)) {
        const size_t size = h.size ? (size_t)h.size : n;
        if (size > n) break;
        if (h.type != 1 && h.stream == 0) {
            const int count = h.blocks * 256;
            if (h.channels() != channels || !frame(d, size, h, channels, frames - done, out + (size_t)done * channels)) reset();
            done += count;
        }
        d += size; n -= size;
    }
}

bool Ac3Core::frame(const uint8_t* d, size_t n, const Header& h, int channels, int room, float* out) {
    br_.reset(d, n);
    enhanced_ = h.enhanced; full_ = kFull[h.mode]; lfe_ = h.lfe; dual_ = h.mode == 0; rateCode_ = h.rateCode;
    if (!info(h)) return false;
    // Tudo que um bloco pode reaproveitar começa do zero em cada quadro.
    memcpy(cplJoin_, kCplJoin, sizeof(cplJoin_)); memcpy(ecplJoin_, kEcplJoin, sizeof(ecplJoin_)); memcpy(spxJoin_, kSpxJoin, sizeof(spxJoin_));
    for (int i = 0; i < 5; i++) { coupled_[i] = extended_[i] = false; firstSpx_[i] = firstCpl_[i] = true; spxAtten_[i] = -1; }
    for (int i = 0; i < kChannels; i++) { delta_[i].n = 0; aht_[i] = false; }
    std::fill(std::begin(end_), std::end(end_), 0);
    std::fill(std::begin(matrix_), std::end(matrix_), false);
    std::fill(std::begin(phase_), std::end(phase_), false);
    gain_[0] = gain_[1] = 1;
    coupling_ = ecpl_ = phaseUse_ = spx_ = false;
    firstLeak_ = true;
    end_[kLfe] = 7;
    if (enhanced_ && !frameInfo(h)) return false;

    // Onde cada canal codificado entra na saída: E D C LFE Ee Ed.
    static const uint8_t place[8][5] = {{0, 1}, {0}, {0, 1}, {0, 2, 1}, {0, 1, 4}, {0, 2, 1, 4}, {0, 1, 4, 5}, {0, 2, 1, 4, 5}};
    float pcm[256];
    for (int blk = 0; blk < h.blocks && room >= 256; blk++, room -= 256, out += 256 * channels) {
        if (!block(h, blk)) return false;
        for (int c = 0; c < full_ + lfe_; c++) {
            const int ch = c == full_ ? kLfe : c;
            transform(ch, pcm);
            if (ch == kLfe) {
                if (channels == 6) for (int i = 0; i < 256; i++) out[i * 6 + 3] = pcm[i];
                continue;
            }
            const int at = place[h.mode][ch];
            // Um surround só vai para os dois lados, com 3 dB a menos em cada.
            if ((h.mode == 4 || h.mode == 5) && at == 4) for (int i = 0; i < 256; i++) out[i * 6 + 4] = out[i * 6 + 5] = pcm[i] * 0.70710678f;
            else for (int i = 0; i < 256; i++) out[i * channels + at] = pcm[i];
        }
    }
    return true;
}

bool Ac3Core::info(const Header& h) {
    BitBuf& b = br_;
    const int m = h.mode;
    auto opt = [&](int bits) { if (b.get1()) b.skip(bits); };
    if (!h.enhanced) {
        b.skip(40 + 8 + 3);
        if ((m & 1) && m != 1) b.skip(2);
        if (m & 4) b.skip(2);
        if (m == 2) b.skip(2);
        b.skip(1);
        for (int i = 0; i < (m == 0 ? 2 : 1); i++) { b.skip(5); opt(8); opt(8); opt(7); }
        b.skip(2);
        opt(14); opt(14);
        if (b.get1()) b.skip(8 * ((int)b.get(6) + 1));
        return !b.overrun();
    }
    b.skip(45);
    for (int i = 0; i < (m == 0 ? 2 : 1); i++) { b.skip(5); opt(8); }
    if (b.get1()) {                                          // como misturar
        if (m > 2) b.skip(2);
        if ((m & 1) && m > 2) b.skip(6);
        if (m & 4) b.skip(6);
        if (h.lfe) opt(5);
        if (h.type == 0) {
            opt(6);
            if (m == 0) opt(6);
            opt(6);
            switch (b.get(2)) {
                case 1: b.skip(5); break;
                case 2: b.skip(12); break;
                case 3: b.skip(8 * ((int)b.get(5) + 2)); break;
                default: break;
            }
            if (m < 2) for (int i = 0; i < (m == 0 ? 2 : 1); i++) opt(14);
            if (b.get1()) {
                if (h.blocks == 1) b.skip(5);
                else for (int i = 0; i < h.blocks; i++) opt(5);
            }
        }
    }
    if (b.get1()) {                                          // informativo
        b.skip(5);
        if (m == 2) b.skip(4);
        if (m >= 6) b.skip(2);
        for (int i = 0; i < (m == 0 ? 2 : 1); i++) opt(8);
        b.skip(1);
    }
    if (h.type == 0 && h.blocks != 6) b.skip(1);
    if (h.type == 2 && (h.blocks == 6 || b.get1())) b.skip(6);
    if (b.get1()) b.skip(8 * ((int)b.get(6) + 1));
    return !b.overrun();
}

bool Ac3Core::frameInfo(const Header& h) {
    BitBuf& b = br_;
    const int blocks = h.blocks;
    const bool perBlock = blocks != 6 || b.get1();
    ahtFrame_ = blocks == 6 && b.get1();
    snrStrategy_ = b.get(2);
    const bool transient = b.get1();
    blockSwitch_ = b.get1(); ditherFlags_ = b.get1(); bitModel_ = b.get1(); fastGains_ = b.get1();
    deltaFlags_ = b.get1(); skipFlags_ = b.get1();
    const bool atten = b.get1();
    if (snrStrategy_ == 3) return false;

    int cplBlocks = 0;
    for (int i = 0; i < blocks; i++) {
        cplNew_[i] = h.mode > 1 && (i == 0 || b.get1());
        cplOn_[i] = cplNew_[i] ? b.get1() : i > 0 && cplOn_[i - 1];
        cplBlocks += cplOn_[i];
    }
    memset(strategy_, 0, sizeof(strategy_));
    if (perBlock) {
        for (int i = 0; i < blocks; i++) {
            if (cplOn_[i]) strategy_[i][kCpl] = (uint8_t)b.get(2);
            for (int c = 0; c < full_; c++) strategy_[i][c] = (uint8_t)b.get(2);
        }
    } else {
        if (h.mode > 1 && cplBlocks > 0) { const int code = b.get(5); for (int i = 0; i < 6; i++) strategy_[i][kCpl] = kFrameExp[code][i]; }
        for (int c = 0; c < full_; c++) { const int code = b.get(5); for (int i = 0; i < 6; i++) strategy_[i][c] = kFrameExp[code][i]; }
    }
    if (lfe_) for (int i = 0; i < blocks; i++) strategy_[i][kLfe] = (uint8_t)b.get1();
    if (h.type == 0 && (blocks == 6 || b.get1())) b.skip(5 * full_);
    if (ahtFrame_) {
        // Só quem manda expoentes uma vez no quadro pode usar o AHT.
        auto once = [&](int ch) {
            int n = 0;
            for (int i = 0; i < 6; i++) n += strategy_[i][ch] != 0 || (ch == kCpl && cplNew_[i]);
            return n == 1;
        };
        aht_[kCpl] = cplBlocks == 6 && once(kCpl) && b.get1();
        for (int c = 0; c < full_; c++) aht_[c] = once(c) && b.get1();
        aht_[kLfe] = lfe_ && once(kLfe) && b.get1();
    }
    if (snrStrategy_ == 0) {
        coarse_ = b.get(6);
        std::fill(std::begin(fine_), std::end(fine_), (int)b.get(4));
    }
    // O encobrimento do pré-ruído (E.2.7) é só acabamento: lê e não aplica.
    if (transient) for (int c = 0; c < full_; c++) if (b.get1()) b.skip(18);
    if (atten) for (int c = 0; c < full_; c++) if (b.get1()) spxAtten_[c] = b.get(5);
    if (blocks != 1 && b.get1()) {
        int bits = 0;
        while ((1 << bits) < h.size / 2) bits++;
        b.skip((blocks - 1) * (4 + bits));
    }
    return !b.overrun();
}

int Ac3Core::bands(const uint8_t* joined, int first, int last, uint8_t* of) const {
    int n = 0;
    for (int s = first; s < last; s++) { if (s == first || !joined[s]) n++; of[s - first] = (uint8_t)(n - 1); }
    return n;
}

bool Ac3Core::spectralExtension(int blk) {
    BitBuf& b = br_;
    if (blk == 0 || b.get1()) {
        spx_ = b.get1();
        if (spx_) {
            for (int c = 0; c < full_; c++) extended_[c] = full_ == 1 || b.get1();
            spxCopy_ = b.get(2);
            spxCode_ = b.get(3);
            const int e = b.get(3);
            spxBegin_ = spxCode_ < 6 ? spxCode_ + 2 : spxCode_ * 2 - 3;
            spxEnd_ = e < 3 ? e + 5 : e * 2 + 3;
            if (spxBegin_ >= spxEnd_ || spxCopy_ >= spxBegin_) return false;
            if (b.get1()) for (int s = spxBegin_ + 1; s < spxEnd_; s++) spxJoin_[s] = (uint8_t)b.get1();
            uint8_t of[17];
            spxBands_ = bands(spxJoin_, spxBegin_, spxEnd_, of);
            std::fill(std::begin(spxSize_), std::end(spxSize_), 0);
            for (int s = 0; s < spxEnd_ - spxBegin_; s++) spxSize_[of[s]] += 12;
        } else {
            for (int c = 0; c < full_; c++) { extended_[c] = false; firstSpx_[c] = true; }
        }
    }
    if (!spx_) return true;
    for (int c = 0; c < full_; c++) {
        if (!extended_[c]) { firstSpx_[c] = true; continue; }
        if (!firstSpx_[c] && !b.get1()) continue;
        firstSpx_[c] = false;
        const float blend = b.get(5) / 32.f;
        const int master = 3 * b.get(2);
        float bin = (float)spxBin(spxBegin_);
        for (int s = 0; s < spxBands_; s++) {
            const int e = b.get(4), m = b.get(2);
            spxGain_[c][s] = std::ldexp(e == 15 ? m / 4.f : (m + 4) / 8.f, 5 - e - master);
            const float noise = std::clamp((bin + 0.5f * spxSize_[s]) / spxBin(spxEnd_) - blend, 0.f, 1.f);
            spxNoise_[c][s] = std::sqrt(noise);
            spxSignal_[c][s] = std::sqrt(1 - noise);
            bin += spxSize_[s];
        }
    }
    return true;
}

bool Ac3Core::coupling(const Header& h, int blk) {
    BitBuf& b = br_;
    const bool fresh = enhanced_ ? cplNew_[blk] : b.get1();
    if (fresh) {
        coupling_ = enhanced_ ? cplOn_[blk] : b.get1();
        phaseUse_ = ecpl_ = false;
        if (coupling_) {
            if (h.mode < 2) return false;
            ecpl_ = enhanced_ && b.get1();
            for (int c = 0; c < full_; c++) coupled_[c] = (enhanced_ && h.mode == 2) || b.get1();
            if (!ecpl_ && h.mode == 2) phaseUse_ = b.get1();
            cplCode_ = b.get(4);
            uint8_t of[22];
            if (ecpl_) {
                const int first = cplCode_ < 3 ? cplCode_ * 2 : cplCode_ < 13 ? cplCode_ + 2 : cplCode_ * 2 - 10;
                const int last = !spx_ ? (int)b.get(4) + 7 : spxCode_ < 6 ? spxCode_ + 5 : spxCode_ * 2;
                if (first >= last) return false;
                if (b.get1()) for (int s = std::max(9, first + 1); s < last; s++) ecplJoin_[s] = (uint8_t)b.get1();
                cplBands_ = bands(ecplJoin_, first, last, of);
                start_[kCpl] = kEcplStart[first];
                end_[kCpl] = kEcplStart[last];
                for (int s = first; s < last; s++) std::fill(cplBandOf_ + kEcplStart[s], cplBandOf_ + kEcplStart[s + 1], of[s - first]);
            } else {
                const int last = 3 + (!spx_ ? (int)b.get(4) : spxCode_ < 6 ? spxCode_ - 2 : spxCode_ * 2 - 7);
                if (cplCode_ >= last) return false;
                if (!enhanced_ || b.get1()) for (int s = cplCode_ + 1; s < last; s++) cplJoin_[s] = (uint8_t)b.get1();
                cplBands_ = bands(cplJoin_, cplCode_, last, of);
                start_[kCpl] = 37 + 12 * cplCode_;
                end_[kCpl] = 37 + 12 * last;
                for (int s = cplCode_; s < last; s++) std::fill(cplBandOf_ + 37 + 12 * s, cplBandOf_ + 49 + 12 * s, of[s - cplCode_]);
            }
        } else {
            for (int c = 0; c < full_; c++) { coupled_[c] = false; firstCpl_[c] = true; }
            firstLeak_ = true;
        }
    }
    if (!coupling_) return true;
    if (ecpl_) {
        b.skip(1);
        bool any = false;
        for (int c = 0; c < full_; c++) {
            if (!coupled_[c]) { firstCpl_[c] = true; continue; }
            const bool amps = firstCpl_[c] || b.get1();
            const bool extra = any && (firstCpl_[c] || b.get1());
            firstCpl_[c] = false;
            if (amps) for (int s = 0; s < cplBands_; s++) {
                static const uint8_t mant[4] = {0x1b, 0x17, 0x13, 0x10};
                const int a = b.get(5);
                cplGain_[c][s] = a == 31 ? 0.f : a == 0 ? 1.f : std::ldexp(mant[(a - 1) & 3] / 32.f, -((a - 1) >> 2));
            }
            if (extra) b.skip(9 * (cplBands_ - 1));
            if (any) b.skip(1);
            any = true;
        }
        return true;
    }
    bool changed = false;
    for (int c = 0; c < full_; c++) {
        if (!coupled_[c]) { firstCpl_[c] = true; continue; }
        const bool now = (enhanced_ && firstCpl_[c]) || b.get1();
        firstCpl_[c] = false;
        if (!now) continue;
        changed = true;
        const int master = 3 * b.get(2);
        for (int s = 0; s < cplBands_; s++) {
            const int e = b.get(4), m = b.get(4);
            cplGain_[c][s] = std::ldexp(e == 15 ? m / 16.f : (m + 16) / 32.f, 3 - e - master);
        }
    }
    if (h.mode == 2 && phaseUse_ && changed) for (int s = 0; s < cplBands_; s++) phase_[s] = b.get1();
    if (!phaseUse_) std::fill(std::begin(phase_), std::end(phase_), false);
    return true;
}

// `first` é onde vai o primeiro expoente de grupo; `count`, quantos expoentes o canal precisa a partir dali.
bool Ac3Core::exponents(int ch, int strategy, int first, int count) {
    const int size = strategy == 3 ? 4 : strategy;
    int e = br_.get(4);
    uint8_t* to = exp_[ch];
    if (ch == kCpl) e *= 2;
    else to[0] = (uint8_t)e;
    for (int done = 0; done < count;) {
        const int g = br_.get(7);
        const int d[3] = {g / 25, g % 25 / 5, g % 5};
        for (int k = 0; k < 3; k++) {
            e += d[k] - 2;
            if (e < 0 || e > 24 || g > 124) return false;
            for (int j = 0; j < size; j++, done++) if (first + done < 256) to[first + done] = (uint8_t)e;
        }
    }
    return true;
}

void Ac3Core::allocate(int ch) {
    const int start = start_[ch], end = end_[ch];
    if (end <= start) return;
    int psd[256], band[51], excite[50];
    for (int i = start; i < end; i++) psd[i] = 3072 - (exp_[ch][i] << 7);
    const int first = bandOf.v[start], last = bandOf.v[end - 1] + 1;
    for (int k = first, i = start; k < last; k++) {
        int sum = psd[i++];
        for (const int stop = std::min<int>(kBand[k + 1], end); i < stop; i++) {
            const int c = sum - psd[i];
            sum = std::max(sum, psd[i]) + kLogAdd[std::min(std::abs(c) >> 1, 255)];
        }
        band[k] = sum;
    }
    const int fgain = (fast_[ch] + 1) * 0x80;
    int fast = 0, slow = 0, begin = first;
    if (first == 0) {
        const bool isLfe = last == 7;                        // a última banda do LFE não olha para a seguinte
        int low = lowComp(0, band[0], band[1], 0);
        excite[0] = band[0] - fgain - low;
        low = lowComp(low, band[1], band[2], 1);
        excite[1] = band[1] - fgain - low;
        begin = 7;
        for (int k = 2; k < 7; k++) {
            const bool next = !isLfe || k != 6;
            if (next) low = lowComp(low, band[k], band[k + 1], k);
            fast = band[k] - fgain;
            slow = band[k] - slowGain_;
            excite[k] = fast - low;
            if (next && band[k] <= band[k + 1]) { begin = k + 1; break; }
        }
        const int stop = std::min(last, 22);
        for (int k = begin; k < stop; k++) {
            if (!isLfe || k != 6) low = lowComp(low, band[k], band[k + 1], k);
            fast = std::max(fast - fastDecay_, band[k] - fgain);
            slow = std::max(slow - slowDecay_, band[k] - slowGain_);
            excite[k] = std::max(fast - low, slow);
        }
        begin = 22;
    } else {
        fast = fastLeak_;
        slow = slowLeak_;
    }
    for (int k = begin; k < last; k++) {
        fast = std::max(fast - fastDecay_, band[k] - fgain);
        slow = std::max(slow - slowDecay_, band[k] - slowGain_);
        excite[k] = std::max(fast, slow);
    }
    int mask[50];
    for (int k = first; k < last; k++) {
        if (band[k] < knee_) excite[k] += (knee_ - band[k]) >> 2;
        mask[k] = std::max<int>(excite[k], kHearing[rateCode_][k]);
    }
    const Delta& d = delta_[ch];
    for (int s = 0, k = 0; s < d.n; s++) {
        k += d.offset[s];
        const int step = (d.value[s] >= 4 ? d.value[s] - 3 : d.value[s] - 4) * 128;
        for (int j = 0; j < d.length[s]; j++, k++) if (k >= first && k < last) mask[k] += step;
    }
    const int snr = ((coarse_ - 15) * 16 + fine_[ch]) * 4;
    const uint8_t* table = aht_[ch] ? kHebap : kBap;
    for (int k = first, i = start; k < last; k++) {
        const int m = (std::max(0, mask[k] - snr - floor_) & 0x1fe0) + floor_;
        for (const int stop = std::min<int>(kBand[k + 1], end); i < stop; i++) bap_[ch][i] = table[std::clamp((psd[i] - m) >> 5, 0, 63)];
    }
}

void Ac3Core::mantissas(int ch) {
    static const float scale[25] = {1.f, 1.f / 2, 1.f / 4, 1.f / 8, 1.f / 16, 1.f / 32, 1.f / 64, 1.f / 128, 1.f / 256, 1.f / 512, 1.f / 1024,
        1.f / 2048, 1.f / 4096, 1.f / 8192, 1.f / 16384, 1.f / 32768, 1.f / 65536, 1.f / 131072, 1.f / 262144, 1.f / 524288, 1.f / 1048576,
        1.f / 2097152, 1.f / 4194304, 1.f / 8388608, 1.f / 16777216};
    static const uint8_t bits[16] = {0, 0, 0, 3, 0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 14, 16};
    BitBuf& b = br_;
    const bool fill = ch < full_ && dither_[ch];             // o acoplado ganha ruído em cada canal, em uncouple
    for (int i = start_[ch]; i < end_[ch]; i++) {
        float v = 0;
        const int bap = bap_[ch][i];
        switch (bap) {
            case 0: v = fill ? dither() : 0; break;
            case 1:
                if (threeLeft_ == 0) {
                    const int g = b.get(5);
                    v = (g / 9 - 1) * (2 / 3.f); three_[0] = (g % 3 - 1) * (2 / 3.f); three_[1] = (g % 9 / 3 - 1) * (2 / 3.f);
                    threeLeft_ = 2;
                } else v = three_[--threeLeft_];
                break;
            case 2:
                if (fiveLeft_ == 0) {
                    const int g = b.get(7);
                    v = (g / 25 - 2) * 0.4f; five_[0] = (g % 5 - 2) * 0.4f; five_[1] = (g % 25 / 5 - 2) * 0.4f;
                    fiveLeft_ = 2;
                } else v = five_[--fiveLeft_];
                break;
            case 4:
                if (elevenLeft_ == 0) {
                    const int g = b.get(7);
                    v = (g / 11 - 5) * (2 / 11.f); eleven_ = (g % 11 - 5) * (2 / 11.f);
                    elevenLeft_ = 1;
                } else { v = eleven_; elevenLeft_ = 0; }
                break;
            case 3: v = ((int)b.get(3) - 3) * (2 / 7.f); break;
            case 5: v = ((int)b.get(4) - 7) * (2 / 15.f); break;
            default: {
                const int n = bits[bap];
                v = (float)((int32_t)(b.get(n) << (32 - n))) * (1.f / 2147483648.f);
            }
        }
        coef_[ch][i] = v * scale[exp_[ch][i]];
    }
}

// AHT (E.2.4): os seis blocos de cada frequência chegam juntos, passados por uma DCT.
void Ac3Core::hybridMantissas(int ch) {
    static const uint8_t bits[20] = {0, 2, 3, 4, 5, 7, 8, 9, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 14, 16};
    static const int16_t (*const vectors[8])[6] = {nullptr, kVq1, kVq2, kVq3, kVq4, kVq5, kVq6, kVq7};
    static const struct Dct {
        float v[6][6];
        Dct() { for (int m = 0; m < 6; m++) for (int j = 0; j < 6; j++) v[m][j] = j ? (float)(M_SQRT2 * std::cos(j * (2 * m + 1) * M_PI / 12)) : 1.f; }
    } dct;
    BitBuf& b = br_;
    hybrid_[ch].assign(6 * 256, 0.f);
    const int mode = b.get(2), limit = mode < 2 ? 12 : 17;
    uint8_t gains[256] = {};                                 // 0, 1 ou 2: vezes 1, 2 ou 4
    if (mode) {
        int left = 0, group = 0;
        for (int i = start_[ch]; i < end_[ch]; i++) {
            if (bap_[ch][i] < 8 || bap_[ch][i] >= limit) continue;
            if (mode < 3) { gains[i] = b.get1() ? (uint8_t)mode : 0; continue; }
            if (left == 0) { group = std::min<int>(b.get(5), 26); left = 3; }
            left--;
            gains[i] = (uint8_t)(left == 2 ? group / 9 : left == 1 ? group / 3 % 3 : group % 3);
        }
    }
    auto fraction = [&](int n) { return (float)((int32_t)(b.get(n) << (32 - n))) * (1.f / 2147483648.f); };
    for (int i = start_[ch]; i < end_[ch]; i++) {
        const int q = bap_[ch][i];
        if (q == 0) continue;
        float x[6];
        if (q < 8) {
            const int16_t* v = vectors[q][b.get(bits[q])];
            for (int j = 0; j < 6; j++) x[j] = v[j] / 32768.f;
        } else {
            const int g = gains[i], m = bits[q];
            const int16_t* r = kRemap[q - 8][g];
            for (float& y : x) {
                if (g) {
                    y = fraction(m - g);
                    if (y != -1.f) { y /= (float)(1 << g); continue; }
                    y = fraction(g == 1 ? m - 1 : m);        // a marca avisa que vem um valor grande
                } else y = fraction(m);
                y += (y * r[0] + (y < 0 ? r[2] : r[1])) / 32768.f;
            }
        }
        const float scale = std::ldexp(1.f, -exp_[ch][i]);
        for (int k = 0; k < 6; k++) {
            float sum = 0;
            for (int j = 0; j < 6; j++) sum += x[j] * dct.v[k][j];
            hybrid_[ch][(size_t)k * 256 + i] = sum * scale;
        }
    }
}

void Ac3Core::uncouple(int ch) {
    for (int i = start_[kCpl]; i < end_[kCpl]; i++) {
        const int s = cplBandOf_[i];
        const float v = bap_[kCpl][i] ? coef_[kCpl][i] : dither_[ch] ? std::ldexp(dither(), -exp_[kCpl][i]) : 0.f;
        coef_[ch][i] = v * cplGain_[ch][s] * (ch == 1 && phase_[s] ? -1.f : 1.f);
    }
}

void Ac3Core::extend(int ch) {
    float* c = coef_[ch];
    const int from = spxBin(spxCopy_), border = spxBin(spxBegin_);
    int copy = from, at = border;
    float energy[17];
    bool wrapped[17];
    for (int s = 0; s < spxBands_; s++) {
        wrapped[s] = copy + spxSize_[s] > border;
        if (wrapped[s]) copy = from;
        float sum = 0;
        for (int i = 0; i < spxSize_[s]; i++, at++) {
            if (copy == border) copy = from;
            c[at] = c[copy++];
            sum += c[at] * c[at];
        }
        energy[s] = std::sqrt(sum / spxSize_[s]);
    }
    if (spxAtten_[ch] >= 0) {
        float notch[3];
        for (int i = 0; i < 3; i++) notch[i] = std::exp2(-(i + 1) * (spxAtten_[ch] + 1) / 15.f);
        for (int s = 0, i = border; s < spxBands_; i += spxSize_[s++])
            if (s == 0 || wrapped[s]) for (int k = -2; k <= 2; k++) c[i + k] *= notch[2 - std::abs(k)];
    }
    at = border;
    for (int s = 0; s < spxBands_; s++) {
        // dither() vai até 0,707; raiz de 6 leva à variância 1.
        const float noise = energy[s] * spxNoise_[ch][s] * 2.4494897f;
        for (int i = 0; i < spxSize_[s]; i++, at++) c[at] = (c[at] * spxSignal_[ch][s] + dither() * noise) * spxGain_[ch][s];
    }
}

bool Ac3Core::block(const Header& h, int blk) {
    BitBuf& b = br_;
    for (int c = 0; c < full_; c++) short_[c] = (!enhanced_ || blockSwitch_) && b.get1();
    for (int c = 0; c < full_; c++) dither_[c] = (enhanced_ && !ditherFlags_) || b.get1();
    for (int i = 0; i < (h.mode == 0 ? 2 : 1); i++) if (b.get1()) {
        const int v = b.get(8);
        gain_[i] = std::ldexp(0.5f + (v & 31) / 64.f, ((int8_t)v >> 5) + 1);
    }
    if (enhanced_ && !spectralExtension(blk)) return false;
    if (!coupling(h, blk)) return false;
    if (h.mode == 2 && ((enhanced_ && blk == 0) || b.get1())) {
        int n = 4;
        if (ecpl_) n = cplCode_ < 3 ? cplCode_ : cplCode_ < 5 ? 3 : 4;
        else if (coupling_) n = cplCode_ == 0 ? 2 : cplCode_ < 3 ? 3 : 4;
        else if (spx_ && spxCode_ < 2) n = 3;
        for (int i = 0; i < 4; i++) matrix_[i] = i < n && b.get1();
    }
    uint8_t* how = strategy_[enhanced_ ? blk : 0];
    if (!enhanced_) {
        how[kCpl] = coupling_ ? (uint8_t)b.get(2) : 0;
        for (int c = 0; c < full_; c++) how[c] = (uint8_t)b.get(2);
        how[kLfe] = lfe_ ? (uint8_t)b.get1() : 0;
    }
    for (int c = 0; c < full_; c++) if (how[c]) {
        if (coupled_[c]) end_[c] = start_[kCpl];
        else if (extended_[c]) end_[c] = spxBin(spxBegin_);
        else {
            const int code = b.get(6);
            if (code > 60) return false;
            end_[c] = 3 * (code + 12) + 37;
        }
    }
    if (coupling_ && how[kCpl] && !exponents(kCpl, how[kCpl], start_[kCpl], end_[kCpl] - start_[kCpl])) return false;
    for (int c = 0; c < full_; c++) if (how[c]) {
        if (!exponents(c, how[c], 1, end_[c] - 1)) return false;
        b.skip(2);
    }
    if (lfe_ && how[kLfe] && !exponents(kLfe, 1, 1, 6)) return false;

    if (!enhanced_ || bitModel_) {
        if (b.get1()) {
            slowDecay_ = kSlowDecay[b.get(2)]; fastDecay_ = kFastDecay[b.get(2)]; slowGain_ = kSlowGain[b.get(2)];
            knee_ = kKnee[b.get(2)]; floor_ = kFloor[b.get(3)];
        }
    } else {
        slowDecay_ = kSlowDecay[2]; fastDecay_ = kFastDecay[1]; slowGain_ = kSlowGain[1]; knee_ = kKnee[2]; floor_ = kFloor[7];
    }
    if (enhanced_) {
        if (snrStrategy_ && (blk == 0 || b.get1())) {
            coarse_ = b.get(6);
            if (snrStrategy_ == 1) std::fill(std::begin(fine_), std::end(fine_), (int)b.get(4));
            else {
                if (coupling_) fine_[kCpl] = b.get(4);
                for (int c = 0; c < full_; c++) fine_[c] = b.get(4);
                if (lfe_) fine_[kLfe] = b.get(4);
            }
        }
        const bool own = fastGains_ && b.get1();
        if (coupling_) fast_[kCpl] = own ? b.get(3) : 4;
        for (int c = 0; c < full_; c++) fast_[c] = own ? b.get(3) : 4;
        if (lfe_) fast_[kLfe] = own ? b.get(3) : 4;
        if (h.type == 0 && b.get1()) b.skip(10);
    } else if (b.get1()) {
        coarse_ = b.get(6);
        if (coupling_) { fine_[kCpl] = b.get(4); fast_[kCpl] = b.get(3); }
        for (int c = 0; c < full_; c++) { fine_[c] = b.get(4); fast_[c] = b.get(3); }
        if (lfe_) { fine_[kLfe] = b.get(4); fast_[kLfe] = b.get(3); }
    }
    if (coupling_) {
        if ((enhanced_ && firstLeak_) || b.get1()) { fastLeak_ = (b.get(3) << 8) + 768; slowLeak_ = (b.get(3) << 8) + 768; }
        firstLeak_ = false;
    }
    if ((!enhanced_ || deltaFlags_) && b.get1()) {
        int state[kChannels] = {};
        if (coupling_) state[kCpl] = b.get(2);
        for (int c = 0; c < full_; c++) state[c] = b.get(2);
        for (int i = coupling_ ? -1 : 0; i < full_; i++) {
            Delta& d = delta_[i < 0 ? kCpl : i];
            const int s = state[i < 0 ? kCpl : i];
            if (s == 3) return false;
            if (s == 2) d.n = 0;
            if (s != 1) continue;
            d.n = b.get(3) + 1;
            for (int k = 0; k < d.n; k++) { d.offset[k] = (uint8_t)b.get(5); d.length[k] = (uint8_t)b.get(4); d.value[k] = (uint8_t)b.get(3); }
        }
    }
    if ((!enhanced_ || skipFlags_) && b.get1()) { const int n = b.get(9); b.skip(8 * n); }
    if (b.overrun()) return false;

    // Todos os ajustes de precisão em zero: nenhum valor foi mandado neste bloco.
    int sum = coarse_ + (coupling_ ? fine_[kCpl] : 0) + (lfe_ ? fine_[kLfe] : 0);
    for (int c = 0; c < full_; c++) sum += fine_[c];
    auto spectrum = [&](int ch) {
        if (!aht_[ch] || blk == 0) {
            if (sum) allocate(ch);
            else std::fill(std::begin(bap_[ch]), std::end(bap_[ch]), 0);
        }
        if (!aht_[ch]) return mantissas(ch);
        if (blk == 0) hybridMantissas(ch);
        memcpy(coef_[ch], hybrid_[ch].data() + (size_t)blk * 256, sizeof(coef_[ch]));
        if (ch < full_ && dither_[ch]) for (int i = 0; i < end_[ch]; i++) if (!bap_[ch][i]) coef_[ch][i] = std::ldexp(dither(), -exp_[ch][i]);
    };
    memset(coef_, 0, sizeof(coef_));
    threeLeft_ = fiveLeft_ = elevenLeft_ = 0;
    bool gotCoupling = false;
    for (int c = 0; c < full_; c++) {
        spectrum(c);
        if (!coupled_[c]) continue;
        if (!gotCoupling) spectrum(kCpl);
        gotCoupling = true;
        uncouple(c);
    }
    if (lfe_) spectrum(kLfe);
    if (b.overrun()) return false;

    if (h.mode == 2) {
        static const uint8_t edge[5] = {13, 25, 37, 61, 253};
        const int stop = std::min(end_[0], end_[1]);
        for (int k = 0; k < 4; k++) if (matrix_[k]) for (int i = edge[k]; i < std::min<int>(edge[k + 1], stop); i++) {
            const float l = coef_[0][i], r = coef_[1][i];
            coef_[0][i] = l + r;
            coef_[1][i] = l - r;
        }
    }
    for (int c = 0; c < full_; c++) if (extended_[c]) extend(c);
    return true;
}

void Ac3Core::transform(int ch, float* out) {
    float y[512];
    if (ch != kLfe && short_[ch]) {
        // Duas transformadas curtas; as fases da norma são a comum, deslocada 64 amostras para cada lado.
        float in[128], t[256];
        for (int half = 0; half < 2; half++) {
            for (int k = 0; k < 128; k++) in[k] = coef_[ch][2 * k + half];
            shorts_.full(in, t);
            for (int n = 0; n < 256; n++) {
                const int at = half ? n + 64 : n - 64;
                y[256 * half + n] = at < 0 ? -t[at + 256] : at > 255 ? -t[at - 256] : t[at];
            }
        }
    } else long_.full(coef_[ch], y);
    const float g = gain_[ch == 1 && dual_ ? 1 : 0];
    float* keep = delay_[ch];
    for (int n = 0; n < 256; n++) {
        out[n] = y[n] * g * window_[n] + keep[n];
        keep[n] = y[256 + n] * g * window_[255 - n];
    }
}

} // namespace pm
