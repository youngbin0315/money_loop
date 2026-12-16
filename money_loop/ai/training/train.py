import torch
from transformers import AutoModelForSequenceClassification, AutoTokenizer
from ai.classifier import dataset, MODEL

def train():
    torch.manual_seed(42)
    torch.set_num_threads(min(4, torch.get_num_threads()))
    names, labels = dataset('train')
    classes = sorted(set(labels))
    base = 'monologg/koelectra-small-v3-discriminator'
    tok = AutoTokenizer.from_pretrained(base)
    model = AutoModelForSequenceClassification.from_pretrained(
        base, id2label=dict(enumerate(classes)), label2id={v:i for i,v in enumerate(classes)},
        num_labels=len(classes))
    opt = torch.optim.AdamW(model.parameters(), lr=5e-5)
    model.train()
    for _ in range(5):
        order = torch.randperm(len(names)).tolist()
        for start in range(0, len(names), 8):
            ids = order[start:start+8]
            batch = tok([names[i] for i in ids], padding=True, truncation=True, max_length=48, return_tensors='pt')
            opt.zero_grad()
            loss = model(**batch, labels=torch.tensor([classes.index(labels[i]) for i in ids])).loss
            loss.backward()
            opt.step()
    model.save_pretrained(MODEL)
    tok.save_pretrained(MODEL)

if __name__ == '__main__':
    train()
