#include "bridge.h"
#include "tokenizer.hpp"
#include <openvino/openvino.hpp>
#include "media.hpp"

namespace fs=std::filesystem;
using namespace std;
struct Engine {
    fs::path root;
    Tokenizer tokenizer;
    ov::Core core;
    int mode; // 0: NPU, 1: CPU, 2: initial index
    map<string,ov::CompiledModel> models;
    map<pair<string,int>,ov::InferRequest> requests;

    Engine(const char* path,const char* cache,int mode):
        root(fs::u8path(path)),tokenizer(root/"bpe.bin"),mode(mode) {
        fs::create_directories(fs::u8path(cache));
        core.set_property(ov::cache_dir(cache));

    }
    // Meteor Lake can run out of Level Zero command queues. Keep only
    // the current modality's graphs alive, never a spare query encoder.
    int family = -1;
    void selectFamily(int next) {
        if (mode || family == next) return;
        requests.clear();
        models.clear();
        family = next;
    }
    ov::InferRequest &get(string name,int slot=0){
        auto key=make_pair(name,slot);
        if(!requests.count(key)){
            if(!models.count(name)){
                const bool audio=name.find("audio")!=string::npos;
                string device=mode==0?"NPU":mode==1 || audio?"CPU":"GPU";
                ov::AnyMap config;
                // Default GPU precision produces invalid embeddings for images and short documents on Meteor Lake.
                if(device=="GPU")
                    config.emplace(ov::hint::inference_precision.name(),ov::element::f32);
                auto model=core.compile_model((root/(name+".onnx")).u8string(),device,config);
                auto devices=model.get_property(ov::execution_devices);
                if(devices.empty() || devices.front().find(device)!=0)
                    throw runtime_error("Unexpected OpenVINO execution device");
                models.emplace(name,move(model));
            }
            requests.emplace(key,models.at(name).create_infer_request());
        }
        return requests.at(key);
    }
    static void fillIds(ov::InferRequest &r,const Ids &ids){
        auto input=r.get_tensor("input_ids"),mask=r.get_tensor("attention_mask");
        if(ids.size()>input.get_size()) throw runtime_error("Prompt too long");
        fill_n(input.data<int64_t>(),input.get_size(),0);
        copy(ids.begin(),ids.end(),input.data<int64_t>());
        fill_n(mask.data<int64_t>(),mask.get_size(),0);
        fill_n(mask.data<int64_t>(),ids.size(),1);
    }
    static void normalize(float *out){
        double sum=0;
        for(int i=0;i<768;i++) sum+=out[i]*out[i];
        if(!isfinite(sum) || sum<1e-12) throw runtime_error("Invalid Gemma vector");
        for(int i=0;i<768;i++) out[i]/=float(sqrt(sum));
    }
    static void result(ov::InferRequest &r,float *out){
        auto t=r.get_tensor("sentence_embedding");
        if(t.get_size()!=768) throw runtime_error("Unexpected embedding dimension");
        copy_n(t.data<float>(),768,out);
        normalize(out);
    }
    ov::InferRequest &prepare(const Ids &ids,int slot){
        auto &r=get(ids.size()<=32?"model_text_q32":"model_text_d256",slot);
        fillIds(r,ids);
        return r;
    }
    void text(const Ids &ids,float *out){
        selectFamily(0);
        if(ids.size()<=256){
            auto &r=prepare(ids,0);
            r.infer(); result(r,out); return;
        }
        // Preserve long Swift segments by pooling overlapping token windows.
        fill_n(out,768,0.f);
        for(size_t i=1;i<ids.size()-1;i+=230){
            size_t end=min(ids.size()-1,i+254);
            Ids chunk{2};
            chunk.insert(chunk.end(),ids.begin()+i,ids.begin()+end);chunk.push_back(1);
            float row[768]; text(chunk,row);
            for(int j=0;j<768;j++) out[j]+=row[j];
            if(end==ids.size()-1) break;
        }
        normalize(out);
    }
    void pairText(const char *a,const char *b,float *out){
        selectFamily(0);
        auto x=tokenizer.encode(a),y=tokenizer.encode(b);
        if(x.size()>256 || y.size()>256){text(x,out);text(y,out+768);return;}
        auto &first=prepare(x,0),&second=prepare(y,1);
        inferPair(first,second);
        result(first,out); result(second,out+768);
    }
    static void inferPair(ov::InferRequest &first,ov::InferRequest &second){
        first.start_async();
        try { second.infer(); } catch(...) { first.wait(); throw; }
        first.wait();
    }
    void pairImages(const char *a,const char *b,float *out){
        selectFamily(1);
        auto &x=get("vision_encoder_static_70",0),&y=get("vision_encoder_static_70",1);
        int nx=picture(x,a),ny=picture(y,b);
        inferPair(x,y);
        auto &first=fusion(x,true,nx,0),&second=fusion(y,true,ny,1);
        inferPair(first,second);
        result(first,out); result(second,out+768);
    }
    void media(const char *path,bool image,float *out){
        selectFamily(image ? 1 : 2);
        auto &encoder=get(image?"vision_encoder_static_70":"audio_encoder_static_10s_int8");
        int n=image?picture(encoder,path):sound(encoder,path);
        encoder.infer();
        auto &merge=fusion(encoder,image,n,0);
        merge.infer(); result(merge,out);
    }
    ov::InferRequest &fusion(ov::InferRequest &encoder,bool image,int n,int slot){
        string key=image?"image_features":"audio_features";
        auto &merge=get(image?"model_image_70":"model_audio_250",slot);
        encoder.get_tensor(key).copy_to(merge.get_tensor(key));
        Ids ids{2,image?255999:256000};
        ids.insert(ids.end(),n,image?258880:258881);
        ids.push_back(image?258882:258883);ids.push_back(1);
        fillIds(merge,ids); return merge;
    }
};
API void* du_open(const char *folder,const char *cache,int mode,char *error){
    try{return new Engine(folder,cache,mode);}
    catch(const exception &e){snprintf(error,2048,"%s",e.what());return nullptr;}
}
API void du_close(void *ctx){delete static_cast<Engine*>(ctx);}
API int du_embed(void *ctx,int kind,const char *input,float *output,char *error){
    try{
        auto &engine=*static_cast<Engine*>(ctx);
        if(kind) engine.media(input,kind==1,output);
        else engine.text(engine.tokenizer.encode(input),output);
        return 1;
    } catch(const exception &e){snprintf(error,2048,"%s",e.what());return 0;}
}
API int du_images(void *ctx,const char *a,const char *b,float *out,char *error){
    try{ static_cast<Engine*>(ctx)->pairImages(a,b,out);return 1; }
    catch(const exception &e){snprintf(error,2048,"%s",e.what());return 0;}
}
API int du_pair(void *ctx,const char *a,const char *b,float *out,char *error){
    try{ static_cast<Engine*>(ctx)->pairText(a,b,out);return 1; }
    catch(const exception &e){snprintf(error,2048,"%s",e.what());return 0;}
}
