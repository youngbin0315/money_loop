"""머니루프 한국어 합성 예시를 사용한 QLoRA 처리량 측정. 가중치는 저장하지 않는다."""
import json
import statistics
import time
from pathlib import Path

import torch
from peft import LoraConfig, get_peft_model, prepare_model_for_kbit_training
from transformers import AutoModelForCausalLM, AutoTokenizer, BitsAndBytesConfig

ROOT = Path(__file__).resolve().parents[2]
BASE = ROOT / "build" / "qwen15"


def example(tok, i, detailed):
    cafe = 120000 + i * 1000
    total = 730000 + cafe
    data = {"월소비": total, "전월소비": 700000, "식비": 350000,
            "카페": cafe, "구독료": 45000, "기타": 335000, "이상지출후보": 2}
    answer = (f"이번 달 지출은 {total:,}원으로 지난달보다 {(total / 700000 - 1):.1%} 늘었어요. "
              f"식비와 카페 지출은 전체의 {(350000 + cafe) / total:.1%}예요. "
              "정기 결제 중 최근 사용하지 않은 서비스가 있는지 확인해 보세요.")
    if detailed:
        data["주별합계"] = [210000, 175000, 230000, total-615000]
        data["반복결제후보"] = [12000, 18000, 15000]
        answer += (f" 4주 차에는 {total-615000:,}원을 썼어요. 주별 지출을 비교할 때는 각 주에 포함된 날짜 수를 확인해 주세요. "
                   "이상 지출 후보 두 건은 평소와 금액 차이가 크다는 뜻이에요. "
                   "예정된 큰 결제였는지 거래 내역을 살펴보세요. "
                   "다음 달에는 카페 이용 횟수와 건당 지출을 따로 기록해 보면 변화의 원인을 찾기 쉬워요.")
    messages = [{"role":"system","content":"제공된 합계에 근거해 한국어 소비 보고서를 작성하세요."},
                {"role":"user","content":json.dumps(data, ensure_ascii=False)}]
    prompt = tok.apply_chat_template(messages, tokenize=True, add_generation_prompt=True)
    ids = tok.apply_chat_template(messages + [{"role":"assistant","content":answer}], tokenize=True)
    assert ids[:len(prompt)] == prompt
    return (torch.tensor([ids], device="cuda"),
            torch.tensor([[-100]*len(prompt)+ids[len(prompt):]], device="cuda"))


def main():
    torch.manual_seed(42)
    torch.set_num_threads(4)
    assert torch.cuda.is_available(), "CUDA 사용 불가"
    print(torch.cuda.get_device_name(), torch.__version__, torch.version.cuda, flush=True)
    start = time.perf_counter()
    tok = AutoTokenizer.from_pretrained(BASE)
    quant = BitsAndBytesConfig(load_in_4bit=True, bnb_4bit_quant_type="nf4",
                                bnb_4bit_use_double_quant=True, bnb_4bit_compute_dtype=torch.bfloat16)
    model = AutoModelForCausalLM.from_pretrained(
        BASE, quantization_config=quant, device_map={"":0}, torch_dtype=torch.bfloat16,
        attn_implementation="sdpa")
    model.config.use_cache = False
    model = prepare_model_for_kbit_training(model, gradient_checkpointing_kwargs={"use_reentrant":False})
    model = get_peft_model(model, LoraConfig(r=8, lora_alpha=16, target_modules=["q_proj","v_proj"],
                                             task_type="CAUSAL_LM", lora_dropout=0.05))
    model.train()
    opt = torch.optim.AdamW([p for p in model.parameters() if p.requires_grad], lr=1e-4)
    model.print_trainable_parameters()
    torch.cuda.synchronize()
    print("load_seconds", round(time.perf_counter()-start,2), flush=True)
    results = []
    for detailed in (False, True):
        samples = [example(tok,i,detailed) for i in range(24)]
        times = []
        torch.cuda.reset_peak_memory_stats()
        for step in range(6):
            torch.cuda.synchronize()
            start = time.perf_counter()
            opt.zero_grad(set_to_none=True)
            for ids, labels in samples[4*step:4*step+4]:
                loss = model(input_ids=ids, labels=labels).loss
                (loss/4).backward()
            opt.step()
            torch.cuda.synchronize()
            elapsed = time.perf_counter()-start
            assert torch.isfinite(loss).item()
            if step:
                times.append(elapsed)
            print("step",step,"seconds",round(elapsed,3),"loss",round(loss.item(),3),flush=True)
        result = dict(detailed=detailed,tokens=statistics.mean(x.numel() for x,_ in samples[4:]),
                      seconds_per_example=sum(times)/20,steps=times,
                      peak_mib=round(torch.cuda.max_memory_allocated()/2**20),
                      reserved_mib=round(torch.cuda.max_memory_reserved()/2**20))
        results.append(result)
        print(json.dumps(result),flush=True)
        (ROOT/"build"/"qlora_benchmark.json").write_text(json.dumps(results,indent=2),encoding="utf-8")


if __name__ == "__main__":
    main()
