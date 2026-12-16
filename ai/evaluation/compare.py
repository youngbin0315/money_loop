from sklearn.metrics import accuracy_score, f1_score
from ai.classifier import dataset, baseline, rule, predict, MODEL

names, labels = dataset('test')
assert set(names).isdisjoint(dataset('train')[0])
def report(name, values):
    print(name, len(names), '정확도', accuracy_score(labels, values),
          'Macro F1', f1_score(labels, values, average='macro'))

report('규칙', list(map(rule, names)))
report('TF-IDF', baseline().predict(names))
if MODEL.exists():
    report(*predict(list(names)))
else:
    print('KoELECTRA 학습 전')
