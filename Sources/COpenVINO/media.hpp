#pragma once
#include <complex>
#define STB_IMAGE_IMPLEMENTATION
#define STBI_WINDOWS_UTF8
#define STB_IMAGE_RESIZE_IMPLEMENTATION
#include "stb_image.h"
#include "stb_image_resize2.h"

// The static vision graph takes padded 16x16 RGB patches. Host-side
// cell count avoids the inaccurate image_mask output on Intel NPU.
inline int picture(ov::InferRequest &req,const char *path) {
    int iw,ih,ch;
    std::unique_ptr<unsigned char,decltype(&stbi_image_free)> img(
        stbi_load(path,&iw,&ih,&ch,3),stbi_image_free);
    if(!img) throw std::runtime_error("Invalid media: cannot decode image");
    auto side=[](double ratio){return 3*std::clamp(int(std::sqrt(70*ratio)),1,70);};
    int w=side(double(iw)/ih),h=side(double(ih)/iw);
    std::vector<unsigned char> pixels(w*h*768);
    if(!stbir_resize_uint8_linear(img.get(),iw,ih,0,pixels.data(),w*16,h*16,0,STBIR_RGB))
        throw std::runtime_error("Invalid media: resize failed");
    auto pv=req.get_tensor("pixel_values"),pos=req.get_tensor("pixel_position_ids");
    auto dst=pv.data<float>();
    auto xy=pos.data<int64_t>();
    std::fill_n(dst,pv.get_size(),0.f);
    std::fill_n(xy,pos.get_size(),-1);
    for(int y=0;y<h;y++) for(int x=0;x<w;x++){
        *xy++=x; *xy++=y;
        for(int r=0;r<16;r++){
            auto row=pixels.data()+((y*16+r)*w+x)*48;
            for(int k=0;k<48;k++) *dst++=row[k]/255.f;
        }
    }
    return w*h/9;
}

inline void fft(std::complex<double> *a){
    for(int i=1,j=0;i<512;i++){
        int bit=256;
        while(j&bit){j^=bit;bit>>=1;}
        j^=bit;
        if(i<j) std::swap(a[i],a[j]);
    }
    for(int len=2;len<=512;len*=2){
        auto root=std::polar(1.,-6.283185307179586/len);
        for(int i=0;i<512;i+=len){
            std::complex<double> w=1.;
            for(int j=i;j<i+len/2;j++,w*=root){
                auto u=a[j],v=w*a[j+len/2];
                a[j]=u+v; a[j+len/2]=u-v;
            }
        }
    }
}

// Swift AudioExtractor writes mono PCM16 at 16 kHz. Gemma uses magnitude,
// a periodic Hann window and 128 triangular mel filters without area scaling.
inline int sound(ov::InferRequest &req,const char *path) {
    std::ifstream stream(std::filesystem::u8path(path),std::ios::binary);
    char header[44];
    if(!stream.read(header,44) || memcmp(header,"RIFF",4) || memcmp(header+36,"data",4)
       || header[22]!=1 || header[34]!=16 || memcmp(header+24,"\x80\x3e\0\0",4))
        throw std::runtime_error("Invalid media: expected 16kHz mono PCM16 WAV");
    std::vector<int16_t> pcm(160160);
    stream.read((char*)(pcm.data()+160),320000);
    int n=std::clamp(int((stream.gcount()/2-1)/160),1,999);
    auto features=req.get_tensor("input_features"),mask=req.get_tensor("input_features_mask");
    auto mel=features.data<float>();
    std::fill_n(mel,features.get_size(),0.f);
    memset(mask.data(),0,mask.get_byte_size());
    memset(mask.data(),1,n);
    double edges[130],win[320];
    for(int i=0;i<130;i++) edges[i]=700*(pow(1+8000./700,i/129.)-1);
    for(int i=0;i<320;i++) win[i]=(1-cos(6.283185307179586*i/320))/65536;
    for(int t=0;t<n;t++){
        std::complex<double> a[512]{};
        for(int i=0;i<320;i++) a[i]=win[i]*pcm[t*160+i];
        fft(a);
        double bands[128]{};
        for(int i=0,j=0;i<=256;i++){
            double hz=i*31.25;
            while(j<128 && hz>edges[j+1]) ++j;
            double f=(hz-edges[j])/(edges[j+1]-edges[j]);
            if(j>0) bands[j-1]+=abs(a[i])*(1-f);
            if(j<128) bands[j]+=abs(a[i])*f;
        }
        for(double value:bands) *mel++=float(log(value+.001));
    }
    return (n+3)/4;
}
