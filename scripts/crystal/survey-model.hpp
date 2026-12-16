#pragma once
#include "survey.hpp"
#include <unordered_map>
#include <unordered_set>

namespace grotto::survey {

// 互動檢視才合併小三角形。每個材質單獨取樣，接合處共用相同的量化尺度。
// 正交圖和光線量測直接讀取 World，不使用此網格。
struct Model {
    struct Vertex {int16_t x,y,z,kind;};
    // 沿用封閉曲面的原始三角形，用 stencil 奇偶規則顯示剖面。
    struct Solid {
        uint32_t first=0,count=0;
        void next(size_t i){
            if(count==0)first=uint32_t(i);
            if(first+count!=i)throw std::runtime_error("Noncontiguous survey solid");
            count+=3;
        }
    } roof,crystal;
    std::vector<Vertex> vertices;
    std::vector<uint32_t> indices;
    std::vector<F> track;
    explicit Model(const Survey& s){
        const auto& w=s.w;
        struct Cell {V sum;int count,kind;};
        std::vector<Cell> cells;
        std::unordered_map<uint64_t,uint32_t> lookup;
        std::vector<uint32_t> mapping;
        mapping.reserve(w.vertices.size());
        for(auto& v:w.vertices){
            V a=pos(v.p);
            int kind=int(v.p.w);
            if(mapping.size()>=w.roofMesh.end&&mapping.size()<w.roofMesh.exterior)kind=31;
            bool sealed=kind==s.primary||(mapping.size()>=w.roofMesh.first&&mapping.size()<w.roofMesh.limit);
            if(kind>=kGem)kind=kGem+int(w.gems[kind-kGem].ez.w);
            if(sealed){
                mapping.push_back(uint32_t(cells.size()));
                cells.push_back({a,1,kind});
                continue;
            }
            float distance=simd::length(a-s.mouth);
            // 由中心向外逐漸放寬容差，晶島和裂口保留更密的細分。
            float size=2.4f;
            if(fabsf(a.x)<55&&a.z>-3&&a.z<123&&a.y<67)size=1.12f;
            if(fabsf(a.x)<24&&a.z>-3&&a.z<95&&a.y<26)size=.58f;
            if(distance<26)size=.64f;
            if(distance<17||kind==SkylightRim)size=.174f;
            if(kind>=kGem)size=kind==kGem+Heart?.11f:.346f;
            V q=a/size;
            auto bin=[](float t){return uint64_t(uint16_t(int(floorf(t))));};
            uint64_t key=bin(q.x)|(bin(q.y)<<16)|(bin(q.z)<<32)|
                (uint64_t(kind)<<48)|(uint64_t(int(size*300))<<54);
            auto [it,added]=lookup.try_emplace(key,uint32_t(cells.size()));
            if(added)cells.push_back({V{0,0,0},0,kind});
            auto& c=cells[it->second];c.sum+=a;c.count++;mapping.push_back(it->second);
        }
        // WebGL 頂點以 1/128 m 儲存。刪去合併後退化的面和未使用的頂點。
        std::vector<uint32_t> compact(cells.size(),UINT32_MAX);
        auto vertex=[&](uint32_t i){
            if(compact[i]!=UINT32_MAX)return compact[i];
            Cell c=cells[i];
            V q=c.sum*(128.f/c.count);
            auto pack=[](float f){
                if(fabsf(f)>32767.f)throw std::runtime_error("Scene outside survey range");
                return int16_t(lroundf(f));
            };
            uint32_t index=uint32_t(vertices.size());
            vertices.push_back({pack(q.x),pack(q.y),pack(q.z),int16_t(c.kind)});
            return compact[i]=index;
        };
        std::unordered_set<uint64_t> faces;
        for(size_t i=0;i<w.indices.size();i+=3){
            auto a=mapping[w.indices[i]],b=mapping[w.indices[i+1]],c=mapping[w.indices[i+2]];
            if(a==b||a==c||b==c)continue;
            a=vertex(a);b=vertex(b);c=vertex(c);
            // 量化後即使有共面的小三角形，封閉體仍須保留完整配對。
            bool shell=i>=w.roofMesh.index&&i<w.roofMesh.endIndex;
            if(shell||int(w.vertices[w.indices[i]].p.w)==s.primary){
                (shell?roof:crystal).next(indices.size());
                indices.insert(indices.end(),{a,b,c});
                continue;
            }
            auto lo=std::min({a,b,c}),hi=std::max({a,b,c}),mid=a+b+c-lo-hi;
            if(hi>=(1U<<21))throw std::runtime_error("Too many survey vertices");
            if(!faces.insert(uint64_t(lo)|(uint64_t(mid)<<21)|(uint64_t(hi)<<42)).second)continue;
            indices.push_back(a);indices.push_back(b);indices.push_back(c);
        }
        for(int i=0;i<kFrames;i++){
            auto v=viewpoint(i/kFrameRate);
            track.insert(track.end(),{v.eye,v.u,v.v,v.forward});
        }
    }
    // 相鄰三角形多半共用頂點，網頁內嵌差分索引即可離線載入。
    std::vector<uint8_t> deltas()const{
        std::vector<uint8_t> bytes;
        int prev=0;
        for(int index:indices){
            int diff=index-prev;
            unsigned n=diff<0?unsigned(-2*diff-1):unsigned(2*diff);
            while(n>127){
                bytes.push_back((n&127)|128);
                n>>=7;
            }
            bytes.push_back(n);
            prev=index;
        }
        return bytes;
    }
};
} // namespace grotto::survey
