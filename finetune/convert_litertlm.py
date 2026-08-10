# -*- coding: utf-8 -*-
"""convert_litertlm.py — 파인튜닝 병합 체크포인트 → .litertlm (WSL/Linux 전용).

공식 gemma-cookbook FunctionGemma 노트북의 변환 셀을 그대로 옮김.
사용: python convert_litertlm.py <merged_dir> <out_dir>
출력: <out_dir>/functiongemma-ko_q8_ekv1024.litertlm
"""
import os
import sys

from ai_edge_torch.generative.examples.gemma3 import gemma3
from ai_edge_torch.generative.layers import kv_cache
from ai_edge_torch.generative.utilities import converter
from ai_edge_torch.generative.utilities.export_config import ExportConfig

LLM_METADATA = r"""start_token: {
    token_ids: {
        ids: [ 2 ]
    }
}
stop_tokens: {
    token_str: "<end_of_turn>"
}
stop_tokens: {
    token_str: "<start_function_response>"
}
llm_model_type: {
    function_gemma: {}
}
"""


def main():
    checkpoint_dir = sys.argv[1]
    out_dir = sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)

    metadata_path = os.path.join(out_dir, "base_llm_metadata.textproto")
    with open(metadata_path, "w") as f:
        f.write(LLM_METADATA)

    pytorch_model = gemma3.build_model_270m(checkpoint_dir)

    export_config = ExportConfig()
    export_config.kvcache_layout = kv_cache.KV_LAYOUT_TRANSPOSED
    export_config.mask_as_input = True

    converter.convert_to_litert(
        pytorch_model,
        output_path=out_dir,
        output_name_prefix="functiongemma-ko",
        prefill_seq_len=256,
        kv_cache_max_len=1024,
        quantize="dynamic_int8",
        export_config=export_config,
        tokenizer_model_path=os.path.join(checkpoint_dir, "tokenizer.model"),
        base_llm_metadata_path=metadata_path,
        output_format="litertlm",
    )
    print("DONE")


if __name__ == "__main__":
    main()
