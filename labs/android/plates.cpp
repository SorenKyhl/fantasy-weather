#include "scene.hpp"
#include <fstream>
#include <iostream>
using namespace earth;

Bytes load(const std::string &name) {
  std::ifstream in("app/assets/" + name, std::ios::binary | std::ios::ate);
  if (!in)
    throw std::runtime_error("Missing asset " + name);
  Bytes bytes(in.tellg());
  in.seekg(0);
  in.read(reinterpret_cast<char *>(bytes.data()), bytes.size());
  return bytes;
}
int main(int argc, char **argv) {
  try {
    require(argc == 3, "Usage: plates input.json output-directory");
    Json spec;
    std::ifstream(argv[1]) >> spec;
    auto &catalog = spec.at("cities");
    Json attach = {
        {"extraCities", Json(catalog.begin() + 16, catalog.end())},
        {"sample", Json::parse(load("draft/city-bars.json")).at("cities")}};
    Gpu gpu;
    if (std::getenv("GLOBE_SOFTWARE_ASTC"))
      gpu.astc = false;
    std::cout << gpu.name << " ASTC=" << gpu.astc << std::endl;
    Renderer renderer(gpu, load);
    for (const auto &test : spec.at("cases")) {
      auto draft = Json(catalog.begin(), catalog.begin() + 16);
      unsigned w = test.value("width", 1206), h = test.value("height", 2622);
      double now = 0, utc = test.at("utc");
      Scene scene(draft, test, now);
      scene.engine = &renderer;
      scene.resize(V2{float(w) / 3, float(h) / 3}, now);
      scene.command("attach", attach, now, utc);
      auto frame = scene.step(now, utc);
      auto wait = [&](double ms) {
        int ticks = std::max(1, int(round(ms * .06)));
        for (int i = 0; i < ticks; ++i)
          frame = scene.step(now += 1. / 60, utc);
      };
      for (auto &row : test.at("commands")) {
        std::string name = row.at(0);
        if (name == "wait") {
          wait(row[1]);
          continue;
        }
        Json args = row.size() > 1 ? row.at(1) : Json(nullptr);
        Bytes bytes;
        if (name == "map" && args.contains("asset"))
          bytes = load(args.at("asset").get<std::string>().substr(7));
        try {
          scene.command(name, args, now, utc, bytes);
          require(row.size() <= 2, "Expected a rejected command");
        } catch (const Error &e) {
          if (row.size() != 3 || row[2] != e.code)
            throw;
        }
      }
      wait(test.value("settleMs", 900));
      gpu.begin();
      auto image = renderer.draw(frame, w, h);
      auto data = gpu.read(image);
      gpu.submit(true);
      std::string path = std::string(argv[2]) + "/" +
                         test.at("id").get<std::string>() + ".rgba";
      std::ofstream out(path, std::ios::binary);
      out.write(reinterpret_cast<char *>(data->mapped), data->size);
      require(out.good(), "Cannot write host pixels");
      std::cout << path << std::endl;
    }
    return 0;
  } catch (std::exception &e) {
    std::cerr << e.what() << '\n';
    return 1;
  }
}
