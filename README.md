# num
wjwkd 
tnfkr 
djawk wjwkd fltmxm wlrdjq wlrdjqdlqfurzks 


공감타로 수비학 탄생수 사이트. `index.html`을 GitHub Pages가 그대로 보여준다.

- 로그인, 회원 승인, 기록은 Supabase가 맡고, 구조와 보안 규칙은 `supabase/migrations`에 있다.
- 일반인은 코인으로, 관리자가 승인한 상담사 회원은 무료로 결과를 연다. 코인은 데이터베이스 함수로만 움직인다.
- 로그인해야 볼 수 있다. 일반인은 내 기본 결과만 무료이고, 내 생년월일은 한 번만 고칠 수 있다.
- 별자리 날짜는 공감타로 표를 따른다. `index.html`의 `SIGNS`와 데이터베이스의 `private.court`를 함께 고쳐야 한다.
- 유료 풀이 글은 저장소에 두지 않고 데이터베이스의 `texts` 표에만 있다. 관리 화면에서 고친다.
- 계좌, 판매자 정보, 광고단위도 관리 화면에서 넣는다.
- 로그인은 구글과 카카오만 받는다. 이메일과 비밀번호로 가입하는 요청은 데이터베이스에서 막는다.
- `index.html`에 있는 키는 공개용(publishable)이다. 비밀 키는 저장소에 넣지 않는다.
- 관리자는 화면에서 바꿀 수 없고 Supabase에서 `profiles.is_admin`으로 정한다.
