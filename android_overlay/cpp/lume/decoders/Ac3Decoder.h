// Lume — AC-3 e E-AC-3 dentro de M4A/MP4 (inclui Dolby Atmos com base E-AC-3).
#pragma once
#include "../engine/Decoder.h"
#include "Ac3Core.h"
#include "Mp4Demuxer.h"

namespace pm {

class Ac3Decoder final : public Decoder {
public:
    static bool handles(uint32_t codec) { return codec == 0x61632d33 /* ac-3 */ || codec == 0x65632d33 /* ec-3 */; }
    bool open(Source* src, std::string* error) override;
    int read(float* out, int maxFrames) override;
    bool seek(int64_t frame) override;

private:
    bool load(size_t i);
    int64_t time(size_t i) const;              // início do pacote, em amostras
    bool decodePacket(size_t i);

    Source* src_ = nullptr;
    Mp4Demuxer mp4_;
    Ac3Core core_;
    double scale_ = 1.0;                       // amostras por unidade de tempo do contêiner
    int64_t skip_ = 0, end_ = 0, pos_ = 0, pcmStart_ = 0;
    size_t next_ = 0;
    std::vector<uint8_t> packet_;
    std::vector<float> pcm_;
};

} // namespace pm
