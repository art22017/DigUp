"""Benchmark the shipped static graphs with 8-item batches and bounded concurrency."""
from pathlib import Path
import openvino as ov, numpy as np, time, sys
from tokenizers import Tokenizer
root=Path(sys.argv[1])
core=ov.Core()
tok=Tokenizer.from_file(str(root/'tokenizer.json'))
rng=np.random.default_rng(832)
def inputs(ids,n):
    x=np.zeros((1,n),np.int64)
    x[0,:len(ids)]=ids
    return {'input_ids':x,'attention_mask':(np.arange(n)[None,:]<len(ids)).astype(np.int64)}
def picture(i):
    w,h=[(30,18),(24,24),(18,30),(27,21)][i%4]
    p=np.zeros((1,630,768),np.float32)
    y,x=np.indices((h*16,w*16))
    im=np.stack([np.sin(x/(4+i)),np.cos(y/8),np.sin((x+y)/(i+2))],axis=2)*.3+.5
    im[10:30+i*9,5:60+i*20]=rng.random(3)
    p[0,:w*h]=im.reshape(h,16,w,16,3).transpose(0,2,1,3,4).reshape(-1,768)
    pos=np.full((1,630,2),-1,np.int64)
    pos[0,:w*h]=np.indices((h,w))[::-1].reshape(2,-1).T
    return {'pixel_values':p,'pixel_position_ids':pos},inputs([2,255999]+[258880]*(w*h//9)+[258882,1],80)
images=[picture(i) for i in range(8)]
texts=[inputs(tok.encode('title: none | text: '+s*9).ids,256) for s in ['A blue bicycle near a tree. ','Source code and unit tests. ','Чёрный кот рядом с окном. ','Ocean waves at night. ','Search engine performance. ','A photo from 2020. ','Рецепт пирога с яблоками. ','Travel tickets and flights. ']]
gold={}
def batch(model,rows,port,j):
    output=[None]*len(rows)
    q=ov.AsyncInferQueue(model,j)
    def callback(r,i):output[i]=r.get_tensor(port).data.copy()
    q.set_callback(callback)
    for i,row in enumerate(rows): q.start_async(row,i)
    q.wait_all()
    return output
def compile_graph(name,dev):
    t=time.perf_counter()
    config={'PERFORMANCE_HINT':'LATENCY','CACHE_DIR':str(Path('../benchcache').resolve())}
    if dev=='GPU' and '--default-precision' not in sys.argv:
        config['INFERENCE_PRECISION_HINT']='f32'
    m=core.compile_model(str(root/(name+'.onnx')),dev,config)
    print(dev,name,'compile',round(time.perf_counter()-t,2),m.get_property('EXECUTION_DEVICES'),flush=True)
    return m
def test(dev,kind):
    if kind=='image':
        v=compile_graph('vision_encoder_static_70',dev)
        m=compile_graph('model_image_70',dev)
    else:m=compile_graph('model_text_d256',dev)
    def run(j):
        rows=texts
        if kind=='image':
            features=batch(v,[a for a,b in images],'image_features',j)
            rows=[dict(b,image_features=f) for (a,b),f in zip(images,features)]
        z=np.array(batch(m,rows,'sentence_embedding',j)).reshape(8,-1)
        return z/np.linalg.norm(z,axis=1,keepdims=True)
    ref=run(1)
    gold.setdefault(kind,ref)
    for j in [1,2,4,8]:
        times=[]
        for _ in range(3):
            t=time.perf_counter();out=run(j);times.append(time.perf_counter()-t)
        sim=out@gold[kind].T
        print(dev,kind,'jobs',j,'items/s',round(8/np.median(times),2),'seconds',np.round(times,3),'mincos',sim.diagonal().min(),'ordered',bool((sim.argmax(1)==np.arange(8)).all()),flush=True)
for dev in ['CPU','GPU']:
    for kind in ['image','text']:
        try:test(dev,kind)
        except Exception as e: print(dev,kind,str(e)[:800],flush=True)
