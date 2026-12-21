+++
title = "STC：给 AI 用的中文写作规范"
date = 2026-12-21T15:45:38+08:00
tags = ["AI","中文","STC","规范"]
categories = ["work"]
draft = false
+++

![STC：给 AI 用的中文写作规范](/images/2026/12/simplified-technical-chinese.webp)

What：STC 是给 AI 用的开源中文写作规范。 STC 提供表达规则、词表和检查工具，供 AI 生成、审阅和改写中文。

Why：2026 年 10 月，Andrej Karpathy 发帖说，让大模型用 ASD-STE100 来解释东西，读起来清楚得多。ASD-STE100 是航空维修手册用的受控英语：53 条写作规则，加一本约 900 个词的词典，每个词只有一个意思。中文没有对应的东西。

How：比较三个STC（简明技术型中文，Simplified Technical Chinese）的开源实现，最后选了 https://github.com/daimonia-ai/STC-Simplified-Technical-Chinese。其他两个候选者是：
- https://github.com/JICio/simplified-technical-chinese/tree/main/prompts
- https://github.com/mzopedia/simplified-technical-chinese
