#include "Ac3Decoder.h"
#include <algorithm>
#include <cstring>

namespace pm {

bool Ac3Decoder::load(size_t i) {
    const auto& p = mp4_.samples[i];
    if (p.size > (1u << 20)) return false;
    packet_.resize(p.size);
    src_->seek(p.offset);
    return src_->readFully(packet_.data(), p.size);
}

int64_t Ac3Decoder::time(size_t i) const { return (int64_t)(mp4_.sampleTime(i) * scale_ + 0.5); }

bool Ac3Decoder::open(Source* src, std::string* error) {
    src_ = src;
    if (!mp4_.open(src, error)) return false;
    Ac3Core::Header h;
    if (!load(0) || !Ac3Core::header(packet_.data(), packet_.size(), h)) { *error = "Dolby Digital sem quadros válidos"; return false; }
    scale_ = mp4_.timescale ? (double)h.rate / mp4_.timescale : 1.0;
    skip_ = (int64_t)(mp4_.editSkip * scale_ + 0.5);
    end_ = skip_ + (int64_t)((mp4_.editLength >= 0 ? mp4_.editLength : std::max<int64_t>(0, mp4_.mediaDuration - mp4_.editSkip)) * scale_ + 0.5);
    info_.sampleRate = h.rate;
    info_.channels = h.channels();
    info_.totalFrames = end_ - skip_;
    info_.bitrateKbps = (int)((mp4_.bitrate() + 500) / 1000);
    info_.codec = h.enhanced ? "Dolby Digital Plus" : "Dolby Digital";
    pos_ = skip_;
    return true;
}

bool Ac3Decoder::decodePacket(size_t i) {
    if (!load(i)) return false;
    pcmStart_ = time(i);
    const int64_t next = i + 1 < mp4_.samples.size() ? time(i + 1) : pcmStart_ + 1536;
    const int frames = (int)std::clamp<int64_t>(next - pcmStart_, 256, 8 * 1536);
    pcm_.resize((size_t)frames * info_.channels);
    core_.decode(packet_.data(), packet_.size(), info_.channels, frames, (uint32_t)i, pcm_.data());
    return true;
}

int Ac3Decoder::read(float* out, int maxFrames) {
    const int ch = info_.channels;
    int done = 0;
    while (done < maxFrames && pos_ < end_) {
        const int64_t off = pos_ - pcmStart_, have = (int64_t)pcm_.size() / ch;
        if (off >= 0 && off < have) {
            const int n = (int)std::min<int64_t>({have - off, (int64_t)(maxFrames - done), end_ - pos_});
            memcpy(out + (size_t)done * ch, pcm_.data() + off * ch, sizeof(float) * n * ch);
            done += n;
            pos_ += n;
            continue;
        }
        if (next_ >= mp4_.samples.size()) break;
        if (!decodePacket(next_++)) return done > 0 ? done : -1;
    }
    return done;
}

bool Ac3Decoder::seek(int64_t frame) {
    pos_ = std::min(skip_ + std::max<int64_t>(0, frame), end_);
    const size_t p = std::min(mp4_.sampleAt((int64_t)(pos_ / scale_)), mp4_.samples.size() - 1);
    next_ = p > 0 ? p - 1 : 0;                 // um pacote antes, para a sobreposição da transformada
    core_.reset();
    pcm_.clear();
    return true;
}

} // namespace pm
