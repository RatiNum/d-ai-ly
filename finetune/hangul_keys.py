"""한글 문자열 → 두벌식 자판 키 순서(맥 한글 IME 가 조합)."""
CHO = "rRseEfaqQtTdwWczxvg"
JUNG = ["k","o","i","O","j","p","u","P","h","hk","ho","hl","y","n","nj","np","nl","b","m","ml","l"]
JONG = ["","r","R","rt","s","sw","sg","e","f","fr","fa","fq","ft","fx","fv","fg","a","q","qt","t","T","d","w","c","z","x","v","g"]
JAMO = {'ㄱ':'r','ㄲ':'R','ㄴ':'s','ㄷ':'e','ㄸ':'E','ㄹ':'f','ㅁ':'a','ㅂ':'q','ㅃ':'Q','ㅅ':'t','ㅆ':'T','ㅇ':'d','ㅈ':'w','ㅉ':'W','ㅊ':'c','ㅋ':'z','ㅌ':'x','ㅍ':'v','ㅎ':'g',
        'ㅏ':'k','ㅐ':'o','ㅑ':'i','ㅒ':'O','ㅓ':'j','ㅔ':'p','ㅕ':'u','ㅖ':'P','ㅗ':'h','ㅛ':'y','ㅜ':'n','ㅠ':'b','ㅡ':'m','ㅣ':'l'}
def keys(s):
    out = []
    for ch in s:
        o = ord(ch)
        if 0xAC00 <= o <= 0xD7A3:
            n = o - 0xAC00; cho, jung, jong = n // 588, (n % 588) // 28, n % 28
            out.append(CHO[cho] + JUNG[jung] + JONG[jong])
        elif ch in JAMO: out.append('|' + JAMO[ch])   # '|' = 오른쪽 화살표로 앞 음절 조합을 끊는다(과+ㄱ→곽 방지)
        else: out.append(ch)
    return "".join(out)
if __name__ == "__main__":
    import sys; print(keys(sys.argv[1]))
