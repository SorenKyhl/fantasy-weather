#pragma once
#include "geometry.hpp"
#include "gpu.hpp"
#include <functional>
namespace earth {
using Reader = std::function<Bytes(const std::string&)>;
uint32_t word(Data file, size_t offset);
Bytes unpack(Data file, size_t limit);
struct Pixels {
    uint32_t width{}, height{};
    Bytes data;
    static Pixels decode(Data file, int channels, int width = 0, int height = 0);
};
Texture astcTexture(Gpu& gpu, Data file, bool srgb, uint32_t width, uint32_t height);
Texture grayTexture(Gpu& gpu, const Pixels& pixels);
Texture clouds(Gpu& gpu, Pixels pixels, bool regional);
Pixels radar(const Pixels& image);
std::vector<V3> lightning(const Pixels& image);
V4 flash(const std::vector<V3>& cells, float seconds);
Pixels detailTile(const Reader& read, int key);
} // namespace earth
