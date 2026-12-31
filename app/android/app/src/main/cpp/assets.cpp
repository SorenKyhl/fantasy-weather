#include "assets.hpp"
#include <astcenc.h>
#include <bit>
#include <cstring>
#include <lzfse.h>
#include <memory>
#define STBI_ONLY_JPEG
#define STBI_ONLY_PNG
#define STBI_MAX_DIMENSIONS 8192
#define STBI_NO_STDIO
#define STB_IMAGE_IMPLEMENTATION
#include <stb_image.h>

namespace earth {
uint32_t word(Data bytes, size_t offset) {
    require(offset <= bytes.size() && bytes.size() - offset >= 4, "Truncated asset");
    uint32_t value;
    std::memcpy(&value, bytes.data() + offset, 4);
    return value;
}
Bytes unpack(Data file, size_t limit) {
    require(!file.empty() && file.size() <= 16 * 1024 * 1024, "Invalid LZFSE length");
    require(limit && limit < SIZE_MAX, "Invalid LZFSE limit");
    // A small toy can share the 32 MiB ceiling of a large rig. Initializing
    // and shrinking a vector that large can outlast the entire pick. Give
    // the decoder scratch space and keep only the bytes it actually wrote.
    // A full buffer means possible truncation, hence the extra byte.
    auto data = std::make_unique_for_overwrite<uint8_t[]>(limit + 1);
    auto n = lzfse_decode_buffer(data.get(), limit + 1, file.data(), file.size(), nullptr);
    require(n && n <= limit, "Invalid LZFSE stream");
    return Bytes(data.get(), data.get() + n);
}
Pixels Pixels::decode(Data file, int channels, int expectedWidth, int expectedHeight) {
    int w, h, source;
    require(!file.empty() && file.size() <= 32 * 1024 * 1024 &&
                stbi_info_from_memory(file.data(), int(file.size()), &w, &h, &source) && w > 0 && h > 0 &&
                w <= 8192 && h <= 4096 && (!expectedWidth || w == expectedWidth) &&
                (!expectedHeight || h == expectedHeight),
            "Invalid image dimensions");
    std::unique_ptr<unsigned char, decltype(&stbi_image_free)> data(
        stbi_load_from_memory(file.data(), int(file.size()), &w, &h, &source, channels), stbi_image_free);
    require(bool(data), "Image decode failed");
    return {uint32_t(w), uint32_t(h), Bytes(data.get(), data.get() + w * h * channels)};
}

Texture astcTexture(Gpu& gpu, Data file, bool srgb, uint32_t width, uint32_t height) {
    static const uint8_t magic[] = {0xab, 'K', 'T', 'X', ' ', '1', '1', 0xbb, 13, 10, 26, 10};
    unsigned levels = std::bit_width(std::max(width, height));
    require(file.size() >= 64 && !std::memcmp(magic, file.data(), 12) && word(file, 12) == 0x04030201 &&
                !word(file, 16) && !word(file, 24) && word(file, 28) == (srgb ? 0x93d0u : 0x93b0u) &&
                word(file, 36) == width && word(file, 40) == height && !word(file, 44) && !word(file, 48) &&
                word(file, 52) == 1 && word(file, 56) == levels,
            "Expected ASTC 4x4 KTX with complete mip chain");
    std::vector<size_t> offsets;
    Bytes blocks;
    size_t pos = 64ull + word(file, 60);
    std::unique_ptr<astcenc_context, decltype(&astcenc_context_free)> decoder(nullptr, astcenc_context_free);
    if (!gpu.astc) {
        astcenc_config config{};
        require(astcenc_config_init(srgb ? ASTCENC_PRF_LDR_SRGB : ASTCENC_PRF_LDR, 4, 4, 1,
                                    ASTCENC_PRE_FASTEST, ASTCENC_FLG_DECOMPRESS_ONLY,
                                    &config) == ASTCENC_SUCCESS,
                "ASTC config");
        astcenc_context* raw = nullptr;
        require(astcenc_context_alloc(&config, 1, &raw) == ASTCENC_SUCCESS, "ASTC decoder");
        decoder.reset(raw);
    }
    for (unsigned i = 0; i < levels; ++i) {
        uint32_t w = std::max(1u, width >> i), h = std::max(1u, height >> i);
        size_t n = word(file, pos);
        pos += 4;
        require(n == ((w + 3) / 4) * ((h + 3) / 4) * 16 && pos + n <= file.size(), "Invalid ASTC mip");
        offsets.push_back(blocks.size());
        if (gpu.astc) {
            blocks.insert(blocks.end(), file.data() + pos, file.data() + pos + n);
        } else {
            blocks.resize(blocks.size() + w * h * 4);
            void* layer = blocks.data() + offsets.back();
            astcenc_image target{w, h, 1, ASTCENC_TYPE_U8, &layer};
            astcenc_swizzle rgba{ASTCENC_SWZ_R, ASTCENC_SWZ_G, ASTCENC_SWZ_B, ASTCENC_SWZ_A};
            require(astcenc_decompress_image(decoder.get(), file.data() + pos, n, &target, &rgba, 0) ==
                        ASTCENC_SUCCESS,
                    "ASTC mip decode");
            astcenc_decompress_reset(decoder.get());
        }
        pos += n;
    }
    require(pos == file.size(), "Trailing KTX data");
    auto format = gpu.astc ? (srgb ? VK_FORMAT_ASTC_4x4_SRGB_BLOCK : VK_FORMAT_ASTC_4x4_UNORM_BLOCK)
                           : (srgb ? VK_FORMAT_R8G8B8A8_SRGB : VK_FORMAT_R8G8B8A8_UNORM);
    auto texture = gpu.image(width, height, format, levels);
    gpu.write(texture, blocks, 0, offsets);
    return texture;
}

Texture grayTexture(Gpu& gpu, const Pixels& p) {
    require(p.data.size() == size_t(p.width) * p.height, "Invalid grayscale data");
    auto texture =
        gpu.image(p.width, p.height, VK_FORMAT_R8_UNORM, std::bit_width(std::max(p.width, p.height)));
    gpu.write(texture, p.data);
    return texture;
}

Texture clouds(Gpu& gpu, Pixels p, bool regional) {
    require(p.width == 4096 && p.height == 2048 && p.data.size() == p.width * p.height,
            "Invalid infrared image");
    if (!regional) {
        for (uint32_t y = 0; y < p.height; ++y) {
            auto a = y * p.width, b = a + p.width - 1;
            int l = p.data[b - 1], r = p.data[a + 1];
            if (p.data[b] >= 245) p.data[b] = (2 * l + r) / 3;
            if (p.data[a] >= 245) p.data[a] = (l + 2 * r) / 3;
        }
    }
    constexpr int rows = 128;
    std::array<int, rows> bands{};
    for (int i = 0; i < rows; ++i) {
        int counts[256]{}, valid = 0;
        for (int y = i * 16; y < (i + 1) * 16; y += 4)
            for (int x = 0; x < 4096; x += 16) {
                auto v = p.data[y * 4096 + x];
                if (v < 251) {
                    ++counts[v];
                    ++valid;
                }
            }
        int sum = 0;
        for (int v = 0; v < 256; ++v) {
            sum += counts[v];
            if (sum > valid / 10) {
                bands[i] = v;
                break;
            }
        }
    }
    std::array<float, rows + 1> baseline{};
    for (int i = 0; i < rows; ++i)
        baseline[i] =
            (bands[std::max(0, i - 1)] + 2 * bands[i] + bands[std::min(rows - 1, i + 1)]) / (4 * 255.f);
    baseline.back() = regional;
    Bindings b;
    b.textures[0] = grayTexture(gpu, p);
    auto texture = gpu.target(p.width, p.height, VK_FORMAT_R8_UNORM, 13);
    // Match Metal's bounded 256-row cloud jobs. Fragment positions are
    // absolute inside the render area. Only the last band builds mips.
    // Each submission needs a new slice of its own slot's uniform buffer.
    for (uint32_t row = 0; row < p.height; row += 256) {
        if (row) {
            gpu.submit();
            gpu.begin();
        }
        b.buffers[51] = gpu.uniform(baseline);
        gpu.pass({texture}, {}, row, 256);
        gpu.draw({"cloudOptics"}, b);
        gpu.endPass();
    }
    gpu.mipmaps(texture);
    return texture;
}

Pixels radar(const Pixels& image) {
    constexpr int colors[] = {0x918969, 0xA4A16B, 0xC2C39B, 0xC1C5B4, 0xA2A8B4, 0x7B88AE, 0x536AA3,
                              0x5085B7, 0x58C1B8, 0x30D65B, 0x0CAF11, 0x0A730C, 0x84A004, 0xF4CA17,
                              0xF4B217, 0xD00808, 0xA90808, 0xF1B9FD, 0xF174FD, 0x8200E7};
    require(image.width == 2048 && image.height == 1024 && image.data.size() == 2048 * 1024 * 4,
            "Invalid radar map");
    Pixels p{2048, 1024, Bytes(2048 * 1024)};
    for (size_t i = 0; i < p.data.size(); ++i) {
        auto rgba = image.data.data() + i * 4;
        if (rgba[3] <= 160) continue;
        int best = INT32_MAX, nearest = 0;
        for (int j = 0; j < int(std::size(colors)); ++j) {
            int c = colors[j], r = rgba[0] - (c >> 16), g = rgba[1] - ((c >> 8) & 255),
                b = rgba[2] - (c & 255);
            int error = r * r + g * g + b * b;
            if (error < best) {
                best = error;
                nearest = j;
            }
        }
        p.data[i] = uint8_t(255 * clamp((nearest * 5 - 27) / 47.f));
    }
    return p;
}

std::vector<V3> lightning(const Pixels& image) {
    require(image.width == 2048 && image.height == 1024 && image.data.size() == 2048 * 1024 * 4,
            "Invalid lightning map");
    std::vector<V3> result;
    for (unsigned i = 0; i < 2048 * 1024 && result.size() < 32768; ++i) {
        const auto* p = image.data.data() + 4 * i;
        if (p[3] <= 192) continue;
        float lat = .5f - (float(i / 2048) + .5f) / 1024;
        float lon = (float(i % 2048) + .5f) / 2048 - .5f;
        auto direction = radial(pi * lat, 2 * pi * lon);
        result.push_back(direction);
        if (p[1] < 180) result.push_back(direction);
    }
    return result;
}
V4 flash(const std::vector<V3>& cells, float seconds) {
    if (cells.empty()) return {};
    constexpr float interval = 1.57f;
    auto tick = uint32_t(floorf(std::max(0.f, seconds) / interval));
    float t = seconds - tick * interval;
    if (t >= .55f) return {};
    float x = (t - .163f) / .037f;
    float pulse = ramp(0, .038f, t) * expf(-8 * t) + .43f * expf(-x * x);
    uint32_t seed = tick + 0x9e3779b9u;
    seed = (seed ^ (seed >> 16)) * 0x21f0aaad;
    seed = (seed ^ (seed >> 15)) * 0x735a2d97;
    return vec4(cells[seed % cells.size()], pulse);
}

Pixels detailTile(const Reader& read, int key) {
    std::string file = std::to_string(key) + ".jpg";
    auto image = Pixels::decode(read("tiles/" + file), 4, 1040, 1040);
    auto night = Pixels::decode(read("tiles/n" + file), 1, 1040, 1040);
    // RGB is sRGB, alpha is linear VIIRS energy.
    for (size_t i = 0; i < night.data.size(); ++i)
        image.data[i * 4 + 3] = night.data[i];
    return image;
}
} // namespace earth
