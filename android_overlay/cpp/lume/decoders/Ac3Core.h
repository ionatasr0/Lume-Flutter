// Lume — núcleo AC-3 e E-AC-3 (Dolby Digital e Dolby Digital Plus), escrito a partir da norma pública
// ETSI TS 102 366 V1.4.1. As tabelas vêm dela.
//
// Do Atmos (JOC), toca a mistura 5.1 completa que vai no mesmo fluxo; a posição dos objetos é ignorada.
// Fluxos dependentes (7.1) também: o 5.1 do principal já é a mistura inteira.
#pragma once
#include <cstdint>
#include <vector>
#include "../dsp/Bits.h"
#include "../dsp/Mdct.h"

namespace pm {

class Ac3Core {
public:
    Ac3Core();

    struct Header {
        bool enhanced = false;
        int type = 0, stream = 0;      // E-AC-3: 0 principal, 1 dependente, 2 convertido do AC-3
        int size = 0;                  // bytes; no AC-3, zero (um quadro por pacote)
        int rateCode = 0, rate = 0, blocks = 6, mode = 0;
        bool lfe = false;
        int bsid = 0;
        // Canais entregues: mono, estéreo ou sempre 5.1, na ordem E D C LFE Ee Ed.
        int channels() const { return mode == 1 ? 1 : mode == 0 || mode == 2 ? 2 : 6; }
    };
    static bool header(const uint8_t* d, size_t n, Header& h);

    // Decodifica um pacote (um ou mais quadros) em `frames` amostras de `channels` canais. O que faltar ou
    // vier estragado vira silêncio. `seed` faz o ruído de preenchimento ser igual depois de pular.
    void decode(const uint8_t* d, size_t n, int channels, int frames, uint32_t seed, float* out);
    void reset();

private:
    static constexpr int kLfe = 5, kCpl = 6, kChannels = 7;

    bool frame(const uint8_t* d, size_t n, const Header& h, int channels, int room, float* out);
    bool info(const Header& h);                 // bsi
    bool frameInfo(const Header& h);            // audfrm
    bool block(const Header& h, int blk);       // audblk
    bool spectralExtension(int blk);
    bool coupling(const Header& h, int blk);
    bool exponents(int ch, int strategy, int first, int count);
    void allocate(int ch);
    void mantissas(int ch);
    void hybridMantissas(int ch);
    void uncouple(int ch);
    void extend(int ch);
    void transform(int ch, float* out);
    float dither();                             // uniforme em [-0,707, 0,707]
    int bands(const uint8_t* joined, int first, int last, uint8_t* of) const;

    BitBuf br_;
    uint32_t noise_ = 1;
    int full_ = 0;                              // canais de banda inteira
    bool lfe_ = false, dual_ = false;           // dual: dois programas mono, cada um com o seu ganho
    int rateCode_ = 0;

    // quadro
    bool ahtFrame_ = false, blockSwitch_ = false, ditherFlags_ = false, bitModel_ = false, fastGains_ = false;
    bool deltaFlags_ = false, skipFlags_ = false, enhanced_ = false;
    int snrStrategy_ = 0;
    uint8_t strategy_[6][kChannels] = {};
    bool cplNew_[6] = {}, cplOn_[6] = {};
    bool aht_[kChannels] = {};
    int spxAtten_[5] = {};

    // bloco (o que não chega de novo continua valendo)
    bool short_[5] = {}, dither_[5] = {}, coupled_[5] = {}, extended_[5] = {};
    bool firstSpx_[5] = {}, firstCpl_[5] = {}, firstLeak_ = true;
    float gain_[2] = {1, 1};
    bool coupling_ = false, ecpl_ = false, phaseUse_ = false;
    int cplCode_ = 0, cplFirst_ = 0, cplBands_ = 0;
    uint8_t cplJoin_[18] = {}, ecplJoin_[22] = {}, cplBandOf_[256] = {};
    float cplGain_[5][22] = {};
    bool phase_[22] = {}, matrix_[4] = {};
    bool spx_ = false;
    int spxCopy_ = 0, spxBegin_ = 0, spxEnd_ = 0, spxBands_ = 0, spxCode_ = 0;
    uint8_t spxJoin_[17] = {};
    int spxSize_[17] = {};
    float spxGain_[5][17] = {}, spxNoise_[5][17] = {}, spxSignal_[5][17] = {};
    int start_[kChannels] = {}, end_[kChannels] = {};
    int slowDecay_ = 0, fastDecay_ = 0, slowGain_ = 0, knee_ = 0, floor_ = 0;
    int coarse_ = 0, fine_[kChannels] = {}, fast_[kChannels] = {}, fastLeak_ = 0, slowLeak_ = 0;
    struct Delta { int n = 0; uint8_t offset[8], length[8], value[8]; } delta_[kChannels];

    uint8_t exp_[kChannels][256] = {}, bap_[kChannels][256] = {};
    float coef_[kChannels][256] = {};
    std::vector<float> hybrid_[kChannels];      // AHT: 6 blocos de 256
    float three_[2] = {}, five_[2] = {}, eleven_ = 0;
    int threeLeft_ = 0, fiveLeft_ = 0, elevenLeft_ = 0;

    float window_[256], delay_[6][256] = {};
    Imdct long_, shorts_;
};

} // namespace pm
