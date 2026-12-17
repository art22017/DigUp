#pragma once
#include <filesystem>
#include <fstream>
#include <queue>
#include <unordered_map>
#include <string>
#include <vector>
#include <stdexcept>
using Ids = std::vector<int64_t>;

// Gemma's BPE. Candidate positions are stable while the linked list shrinks.
// Stale entries are discarded when either neighbor changes.
class Tokenizer {
    using U = uint32_t;
    struct Rule { U rank, token; };
    std::unordered_map<std::string,U> vocab;
    std::unordered_map<uint64_t,Rule> rules;
    static uint64_t key(U a, U b) { return (uint64_t(a)<<32)|b; }
public:
    explicit Tokenizer(const std::filesystem::path &path) {
        std::ifstream file(path,std::ios::binary);
        file.exceptions(std::ios::badbit|std::ios::failbit);
        auto read = [&]() { U n; file.read((char*)&n,4); return n; };
        U count=read();
        for(U i=0;i<count;i++) {
            U id=read(), len=read();
            if(len>65536) throw std::runtime_error("Bad vocabulary");
            std::string s(len,0);
            file.read(s.data(),len);
            vocab.emplace(std::move(s),id);
        }
        count=read();
        for(U i=0;i<count;i++) {
            U a=read(), b=read(), c=read();
            rules.emplace(key(a,b),Rule{i,c});
        }
    }
    Ids encode(const std::string &s) const {
        struct Symbol { U id; int prev,next; };
        std::vector<Symbol> v;
        auto add=[&](U id){ int i=int(v.size()); v.push_back({id,i-1,i+1}); };
        for(size_t i=0;i<s.size();) {
            unsigned char c=s[i];
            int len=c<128?1:c<224?2:c<240?3:4;
            auto word=c==32?std::string("\xe2\x96\x81"):s.substr(i,len);
            auto it=vocab.find(word);
            if(it!=vocab.end()) add(it->second);
            else for(unsigned char b:word) {
                char name[8]; snprintf(name,sizeof(name),"<0x%02X>",b); add(vocab.at(name));
            }
            i+=len;
        }
        using Pair=std::pair<U,int>;
        std::priority_queue<Pair,std::vector<Pair>,std::greater<Pair>> q;
        auto push=[&](int i){
            if(i<0 || v[i].next>=int(v.size())) return;
            auto it=rules.find(key(v[i].id,v[v[i].next].id));
            if(it!=rules.end()) q.emplace(it->second.rank,i);
        };
        for(int i=0;i<int(v.size());i++) push(i);
        while(!q.empty()) {
            auto [rank,i]=q.top(); q.pop();
            int j=v[i].next;
            if(j>=int(v.size())) continue;
            auto it=rules.find(key(v[i].id,v[j].id));
            if(it==rules.end() || it->second.rank!=rank) continue;
            v[i].id=it->second.token;
            int k=v[j].next;
            v[i].next=k; v[j].next=int(v.size());
            if(k<int(v.size())) v[k].prev=i;
            push(v[i].prev); push(i);
        }
        Ids ids{2};
        for(int i=0;i<int(v.size());i=v[i].next) ids.push_back(v[i].id);
        ids.push_back(1);
        return ids;
    }
};
