#include "camera.hpp"
#include <fstream>
#include <iomanip>
#include <iostream>
#include <string>
using namespace earth;
int main(int argc,char** argv) {
    if (argc!=2) return 2;
    std::ifstream input(argv[1]);
    Camera c;
    Navigation n;
    c.rotation=false;
    double t; float x,y,z,w;
    std::string op;
    std::cout<<std::setprecision(16);
    while (input>>t>>op>>x>>y>>z>>w) {
        V2 p{x,y};
        if (op=="begin") c.begin(t);
        else if (op=="pan") c.pan(p,V2{z,w},t);
        else if (op=="pinch") c.pinch(z,p,t);
        else if (op=="lift") c.endPinch(t);
        else if (op=="end") c.end(t);
        else if (op=="cancel") c.end(t,true);
        else if (op=="fly") c.fly(Pose(x,y,z),t);
        else if (op=="double") c.doubleTap(p,t);
        else if (op=="home") n.home(c,t);
        else if (op=="focus") n.focus(c,Pose(x,y,z),t);
        else if (op=="back") n.back(c,t);
        else if (op=="resize") { c.size=p; n.layout(c); }
        else if (op=="offset") { n.sheet=p; n.layout(c); }
        else if (op=="tilt") c.tilt=x>0;
        else if (op=="rotation") c.rotation=x>0;
        else if (op=="reduce") c.reduced=x>0;
        else if (op!="step") return 3;
        c.step(t);
        auto eye=c.projection().eye;
        double zoom=exp(c.lens.position);
        double a=Projection::degrees(zoom);
        double tilt=(a+c.framing.position*(Projection::degrees(zoom,true)-a))*c.pitch.position;
        std::cout<<t<<','<<c.yaw.position<<','<<c.north.position<<','<<c.lens.position<<','
            <<tilt<<','<<c.shiftX.position<<','<<c.shiftY.position<<','<<eye.x<<','<<eye.y<<','
            <<eye.z<<','<<c.velocity().x<<','<<c.velocity().y<<','<<zoom*c.lens.velocity<<','
            <<int(c.takeFeedback())<<'\n';
    }
    return input.eof() ? 0 : 4;
}
