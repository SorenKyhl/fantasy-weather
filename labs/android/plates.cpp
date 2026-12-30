#include "renderer.hpp"
#include <fstream>
#include <iostream>
#include <nlohmann/json.hpp>
using namespace earth;
using Json=nlohmann::json;

Bytes load(const std::string& name) {
    std::ifstream in("app/assets/"+name,std::ios::binary|std::ios::ate);
    if (!in) throw std::runtime_error("Missing asset "+name);
    Bytes bytes(in.tellg());
    in.seekg(0);
    in.read(reinterpret_cast<char*>(bytes.data()),bytes.size());
    return bytes;
}
int main(int argc,char**argv) {
    try {
        require(argc==3,"Usage: plates input.json output-directory");
        Json cases;
        std::ifstream(argv[1])>>cases;
        Gpu gpu;
        if (std::getenv("GLOBE_SOFTWARE_ASTC")) gpu.astc=false;
        std::cout<<gpu.name<<" ASTC="<<gpu.astc<<std::endl;
        Renderer renderer(gpu,load);
        for (const auto& test : cases) {
            SceneFrame frame;
            auto pose=test.at("pose");
            frame.pose=Pose(pose[0],pose[1],pose[2]);
            unsigned w=test.value("width",1206),h=test.value("height",2622);
            frame.view=Projection(frame.pose,V2{float(w)/3,float(h)/3});
            frame.utc=test.at("utc");
            frame.seconds=test.value("seconds",2.375f);
            frame.clean=true;
            for (auto& layer : test.value("disable",std::vector<std::string>{})) frame.flags.erase(layer);
            gpu.begin();
            auto image=renderer.draw(frame,w,h);
            auto data=gpu.read(image);
            gpu.submit(true);
            std::string path=std::string(argv[2])+"/"+test.at("id").get<std::string>()+".rgba";
            std::ofstream out(path,std::ios::binary);
            out.write(reinterpret_cast<char*>(data->mapped),data->size);
            require(out.good(),"Cannot write host pixels");
            std::cout<<path<<std::endl;
        }
        return 0;
    } catch (std::exception& e) {
        std::cerr<<e.what()<<'\n';
        return 1;
    }
}
