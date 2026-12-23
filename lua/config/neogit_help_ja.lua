-- Japanese explanations for Neogit popup items.
-- actions[popup name][key or English description] / args["--flag"] / config[name]
-- Each entry: { "何が起きるか", "注意", "相当する git コマンド" } (lines, any count).
local M = {}

M.actions = {
  NeogitPullPopup = {
    p = { "push 先リモート（pushRemote）の同名ブランチから取り込みます。", "相当: git pull <pushRemote> <branch>" },
    u = { "上流ブランチ（upstream）から変更を取り込みます。通常の pull はこれです。",
      "ローカルに未 push のコミットがあるとマージコミットができます（-r で rebase に変更可）。",
      "相当: git pull" },
    e = { "リモートとブランチを選んで、そこから取り込みます。", "相当: git pull <remote> <branch>" },
    C = { "ブランチの upstream / pushRemote / rebase 設定を変更する画面を開きます。" },
  },
  NeogitPushPopup = {
    p = { "現在のブランチを push 先リモート（pushRemote）へ送ります。", "相当: git push <pushRemote> <branch>" },
    u = { "現在のブランチを上流ブランチ（upstream）へ送ります。通常の push はこれです。",
      "未設定なら -u を付けると upstream も同時に設定できます。", "相当: git push" },
    e = { "リモートとブランチを選んで送ります。", "相当: git push <remote> <branch>" },
    o = { "現在以外のローカルブランチを選んで送ります。", "相当: git push <remote> <other>:<remote-branch>" },
    r = { "送り元と送り先を refspec で指定して送ります（上級者向け）。", "相当: git push <remote> <src>:<dst>" },
    m = { "リモートに同名ブランチがあるすべてのブランチを送ります。", "相当: git push <remote> :" },
    T = { "タグを1つ選んで送ります。", "相当: git push <remote> <tag>" },
    t = { "ローカルのタグをすべて送ります。", "相当: git push <remote> --tags" },
    C = { "ブランチの push 関連の設定を変更する画面を開きます。" },
  },
  NeogitCommitPopup = {
    c = { "ステージした変更で新しいコミットを作ります。エディタでメッセージを書きます。", "相当: git commit" },
    e = { "ステージした変更を直前のコミットに追加します。メッセージは変えません。",
      "注意: 履歴を書き換えます。push 済みなら force push が必要になります。",
      "相当: git commit --amend --no-edit" },
    a = { "ステージした変更を直前のコミットに追加し、メッセージも編集します。",
      "注意: 履歴を書き換えます。push 済みなら force push が必要になります。", "相当: git commit --amend" },
    w = { "直前のコミットのメッセージだけを書き直します。変更内容はそのままです。",
      "注意: 履歴を書き換えます。", "相当: git commit --amend --only" },
    f = { "選んだコミットへの修正用コミット（fixup!）を作ります。後で rebase --autosquash でまとめます。",
      "相当: git commit --fixup=<commit>" },
    s = { "選んだコミットに統合する squash! コミットを作ります。統合時にメッセージを編集できます。",
      "相当: git commit --squash=<commit>" },
    A = { "選んだコミットの内容を置き換える amend! コミットを作ります（メッセージも変更）。",
      "相当: git commit --fixup=amend:<commit>" },
    n = { "選んだコミットに内容を足しつつメッセージも直す squash! コミットを作ります。" },
    W = { "選んだコミットのメッセージだけを直す reword コミットを作ります。",
      "相当: git commit --fixup=reword:<commit>" },
    F = { "fixup! コミットを作り、すぐに rebase で対象コミットへ統合します。",
      "注意: 履歴を書き換えます。", "相当: git commit --fixup + git rebase -i --autosquash" },
    S = { "squash! コミットを作り、すぐに rebase で対象コミットへ統合します。", "注意: 履歴を書き換えます。" },
    x = { "ステージした変更を、それぞれ関係する過去のコミットへ自動で振り分けます（git absorb が必要）。" },
    g = { "ステージした変更から、ルールベースでコミットメッセージを生成してエディタを開きます。LLM は使いません。" },
    G = { "ルールベースの件名に加えて、LLM が本文を生成してエディタを開きます。" },
  },
  NeogitStashPopup = {
    z = { "ステージ済み・未ステージの変更をまとめて退避し、作業ツリーをきれいにします。", "相当: git stash push" },
    i = { "ステージ済みの変更だけを退避します。", "相当: git stash push --staged" },
    w = { "未ステージの変更だけを退避します。" },
    x = { "変更を退避しますが、ステージ済みの内容は作業ツリーに残します。", "相当: git stash push --keep-index" },
    P = { "選んだファイルだけを退避します。", "相当: git stash push -- <path>" },
    Z = { "作業ツリーは変えずに、現在の状態のスナップショットだけを stash に記録します。" },
    I = { "ステージ済みの変更のスナップショットを記録します（作業ツリーはそのまま）。" },
    W = { "未ステージの変更のスナップショットを記録します（作業ツリーはそのまま）。" },
    r = { "スナップショットを wip 用の ref に記録します。" },
    p = { "退避した変更を戻し、その stash を一覧から削除します。",
      "注意: 衝突すると stash は残ります。", "相当: git stash pop" },
    a = { "退避した変更を戻します。stash は一覧に残ります。", "相当: git stash apply" },
    d = { "選んだ stash を削除します。", "注意: 取り消しは困難です。", "相当: git stash drop" },
    l = { "stash の一覧を表示します。", "相当: git stash list" },
    v = { "stash の内容（差分）を表示します。", "相当: git stash show -p" },
    b = { "stash を作った時点から新しいブランチを作り、そこへ変更を戻します。", "相当: git stash branch" },
    B = { "現在の位置から新しいブランチを作り、stash を戻します。" },
    m = { "stash のメッセージを変更します。" },
    f = { "stash をパッチファイルとして書き出します。" },
  },
  -- i（ステータス画面）で開く無視設定ポップアップ。どれもパターンを1行追記するだけ。
  -- 無視が効くのは未追跡ファイルだけなので、追跡済みなら先に Untrack が必要。
  NeogitIgnorePopup = {
    t = { "リポジトリ直下の .gitignore に追記します。コミットされるので、全員・全PCで無視されます。",
      "全PC共通で無視したい（ビルド成果物・キャッシュなど）ならこれ。",
      "注意: 無視は未追跡ファイルにだけ効きます。追跡済みなら先に Untrack（git rm --cached）が必要です。",
      "相当: echo <pattern> >> .gitignore" },
    s = { "選んだサブディレクトリの .gitignore に追記します。コミットされ、そのディレクトリ以下にだけ効きます。",
      "特定フォルダ用のルールをそのフォルダにまとめたいときに使います。",
      "相当: echo <pattern> >> path/to/.gitignore" },
    p = { "このPCのこのリポジトリだけで無視します（.git/info/exclude に追記）。コミットされず、他のPCには影響しません。",
      "自分しか作らないファイルで、使うPCが少ないなら、各PCで p をするのが手軽です。",
      "全PC共通にしたい・他人も使うリポジトリなら t の方が確実です。",
      "注意: 追跡済みファイルを Untrack してコミットすると、他のPCでは pull 時にファイルが削除されます。",
      "相当: echo <pattern> >> .git/info/exclude" },
    g = { "このPCの全リポジトリで無視します（グローバル gitignore、core.excludesfile に追記）。コミットされません。",
      ".DS_Store やエディタの一時ファイルなど、どのリポジトリでも不要なものに使います。",
      "core.excludesfile が未設定だとこの項目は表示されません。",
      "相当: echo <pattern> >> ~/.config/git/ignore など" },
  },
  -- b（ステータス画面）で開くブランチポップアップ。
  -- 切り替え系（Checkout）は未コミットの変更を持ったまま移動し、作成系（Create）は移動しない。
  -- 変更が消えるのは X（reset）と、D（delete）で未マージのまま消すとき。
  NeogitBranchPopup = {
    b = { "ブランチ・タグ・コミット・リモートブランチのどれかを選んで切り替えます（今のブランチは候補に出ません）。",
      "タグ・コミット・リモートブランチ（origin/foo など）を選ぶと、どのブランチにもいない detached HEAD になります。",
      "そこで作ったコミットは、別のブランチを作らずに移動すると見つけにくくなります。",
      "普段のブランチ移動は l の方が安全です。",
      "相当: git checkout <ref>" },
    l = { "ローカルブランチを選んで切り替えます。リモートにしかないブランチを選ぶと、追跡するローカルブランチを作って切り替えます。",
      "存在しない名前を入力すると、その名前のブランチを新規作成して切り替えます（c と同じ）。",
      "普段のブランチ移動はこれです。",
      "相当: git checkout <branch> / git checkout --track <remote>/<branch>" },
    r = { "最近切り替えたブランチ（reflog の履歴）から選んで切り替えます。",
      "「さっきのブランチに戻りたい」ときに使います。",
      "相当: git checkout <branch>" },
    c = { "開始地点（ブランチ・タグ・コミット）を選び、新しいブランチを作って、そのまま切り替えます。",
      "未コミットの変更は新しいブランチに持ち越されます。",
      "新しい作業を始めるときの標準です。切り替えずに作るだけなら n。",
      "相当: git checkout -b <name> <start>" },
    s = { "今の未 push のコミットと未コミットの変更を新しいブランチへ移し、そのブランチへ切り替えます。元のブランチは上流ブランチ（upstream）の位置まで戻ります。",
      "main に直接コミットしてしまった、というときに「これは別ブランチでやるべきだった」と後から直すための操作です。",
      "上流が設定されていないと、元のブランチは戻らず、ただ新しいブランチへ切り替わるだけです。",
      "注意: 元のブランチのコミットは新ブランチ側に残ります。消えるわけではありません。",
      "相当: git branch <name> && git checkout <name> && git update-ref <old> <upstream>" },
    w = { "ブランチを選ぶ（なければ新規作成する）と、別のフォルダにその作業ツリー（worktree）を作って、そちらを開きます。",
      "今のフォルダは動かさずに、別ブランチの作業を並行して進めたいときに使います。",
      "相当: git worktree add <path> <branch>" },
    n = { "開始地点を選んで、新しいブランチを作ります。切り替えません。今のブランチのままです。",
      "切り替えながら作る c と違い、今の作業を中断せずに、あとで使うブランチだけ用意したいときに使います。",
      "相当: git branch <name> <start>" },
    S = { "今の未 push のコミットを新しいブランチへ移し、今のブランチは上流（upstream）の位置まで戻します。今のブランチに留まります。",
      "s（spin-off）との違いは、新しいブランチへ切り替えない点です。",
      "注意: 今のブランチは git reset --hard で戻るので、未コミットの変更があると消えます。",
      "未コミットの変更がある場合は消さないよう、自動で s と同じ（新ブランチへ切り替える）動きになります。",
      "上流が設定されていないと、ブランチを作るだけで元のブランチは戻りません。",
      "相当: git branch <name> && git reset --hard <upstream>" },
    W = { "新しいブランチを作り、別のフォルダにその作業ツリー（worktree）を作ります。今のフォルダは切り替えません。",
      "相当: git worktree add -b <name> <path>" },
    C = { "ブランチごとの設定（上流ブランチ・pull の方式・push 先など）を変更する画面を開きます。",
      "このポップアップ上部の設定行は今のブランチ用です。C では別のブランチを選んで設定できます。" },
    m = { "ブランチの名前を変更します。",
      "注意: 変更するのはローカルの名前だけです。リモートのブランチ名は変わらないので、push 済みなら、新しい名前で push し直して古い名前を消す必要があります。",
      "相当: git branch -m <old> <new>" },
    X = { "今のブランチを、選んだ位置（ブランチ・タグ・コミットなど）へ強制的に動かします。作業ツリーも同じ内容になります。",
      "「ここまでのコミットはなかったことにする」操作で、それより後のコミットは通常の画面から見えなくなります。",
      "注意: 未コミットの変更があると消えて元に戻せません（その場合は実行前に確認が出ます）。外れたコミットも reflog を探さないと取り戻せません。",
      "push 済みのコミットを消すと、次の push に force が必要になります。",
      "上流ブランチへ合わせたいときは、候補に出る origin/<branch> を選びます。",
      "相当: git reset --hard <ref>" },
    D = { "ブランチを削除します。ローカルのブランチも、リモートブランチ（origin/foo など）も選べます。",
      "未マージのコミットがあると、確認が出ます（続けると、そのコミットはどのブランチからも辿れなくなります）。",
      "リモートブランチを選ぶと、リモートのサーバー上のブランチが消えます。他の人にも影響するので、確認を読んでから進めてください。",
      "今いるブランチを選ぶと、detached HEAD にしてから削除するかを聞かれます。",
      "相当: git branch -d / -D <branch> / git push <remote> --delete <branch>" },
    o = { "今のブランチの上流があるリモートの、プルリクエスト作成ページをブラウザで開きます。",
      "GitHub などの設定は Neogit の git_services で決まります。",
      "上流ブランチが設定されているときだけ表示されます。" },
  },
  -- The help popup's keys come from user config, so it is keyed by name.
  NeogitHelpPopup = {
    ["Commit"] = { "コミット操作のポップアップを開きます（新規コミット・amend・fixup など）。" },
    ["Pull"] = { "リモートの変更を取り込むポップアップを開きます（fetch + merge / rebase）。" },
    ["Push"] = { "ローカルのコミットをリモートへ送るポップアップを開きます。" },
    ["Fetch"] = { "リモートの最新情報を取得するだけのポップアップを開きます。作業中のブランチは変わりません。" },
    ["Stash"] = { "作業中の変更を一時退避・復元するポップアップを開きます。" },
    ["Branch"] = { "ブランチの作成・切り替え・削除などのポップアップを開きます。" },
    ["Merge"] = { "他のブランチを現在のブランチへ統合するポップアップを開きます。" },
    ["Rebase"] = { "コミットを別の土台へ付け替える（履歴を書き換える）ポップアップを開きます。",
      "注意: push 済みのコミットに使うと force push が必要になります。" },
    ["Reset"] = { "ブランチの指す位置を戻すポップアップを開きます。",
      "注意: --hard は未コミットの変更を消します。" },
    ["Revert"] = { "過去のコミットを打ち消す新しいコミットを作るポップアップを開きます。履歴は書き換えません。" },
    ["Cherry Pick"] = { "他のブランチのコミットを現在のブランチへコピーするポップアップを開きます。" },
    ["Log"] = { "コミット履歴を表示するポップアップを開きます。" },
    ["Diff"] = { "差分を表示するポップアップを開きます。" },
    ["Tag"] = { "タグの作成・削除のポップアップを開きます。" },
    ["Remote"] = { "リモートの追加・削除・名前変更のポップアップを開きます。" },
    ["Worktree"] = { "複数の作業ディレクトリ（worktree）を管理するポップアップを開きます。" },
    ["Bisect"] = { "二分探索でバグを入れたコミットを探すポップアップを開きます。" },
    ["Ignore"] = { "ファイルを .gitignore などに追加して無視するポップアップを開きます。" },
    ["Margin"] = { "ステータス画面の余白表示（日時・作者など）を切り替えます。" },
    ["Command"] = { "任意の git コマンドを入力して実行します。" },
    ["History"] = { "Neogit が実行した git コマンドの履歴を表示します。" },
    ["Init"] = { "現在のディレクトリを Git リポジトリとして初期化します。", "相当: git init" },
    ["Stage"] = { "カーソル下のファイル／差分の塊をステージします（次のコミットに含める）。", "相当: git add" },
    ["Stage unstaged"] = { "未ステージの変更をすべてステージします（未追跡ファイルは除く）。", "相当: git add -u" },
    ["Stage all"] = { "未追跡ファイルを含むすべての変更をステージします。", "相当: git add -A" },
    ["Unstage"] = { "カーソル下のファイル／塊をステージから外します。変更自体は残ります。", "相当: git restore --staged" },
    ["Unstage all"] = { "ステージした変更をすべて外します。変更自体は残ります。", "相当: git reset" },
    ["Discard"] = { "カーソル下の変更を破棄します。", "注意: 未コミットの変更は元に戻せません。",
      "相当: git restore / 未追跡なら削除" },
    ["Untrack"] = { "ファイルを Git の管理から外します。ファイル自体は残ります。", "相当: git rm --cached" },
    ["Refresh"] = { "ステータス画面を最新の状態に更新します。" },
    ["Go to file"] = { "カーソル下のファイルを開きます。" },
    ["Toggle"] = { "カーソル下の項目の差分を開閉します。" },
  },
}

-- 設定行（Configure branch など）。名前に今のブランチ名が入るので、
-- "branch.<ブランチ>.merge" は "branch.<name>.merge" のように末尾で引く。
M.config = {
  ["branch.<name>.description"] = { "このブランチの説明文（メモ）を設定します。git の設定に保存されるだけで、動作には影響しません。",
    "何のためのブランチか忘れそうなときに書いておきます。空にすると削除します。" },
  ["branch.<name>.merge"] = { "このブランチの上流ブランチ（upstream）を設定します。pull / push の既定の相手になります。",
    "すでに設定されているときは、押すと解除します（merge と remote の両方を消します）。",
    "リモートブランチを選ぶと push も同じ名前の相手になり、ローカルのブランチを選ぶと、ローカル同士で追跡します。" },
  ["branch.<name>.rebase"] = { "このブランチを pull するとき、マージの代わりに rebase するかを決めます。",
    "true: rebase / false: マージ / pull.rebase: リポジトリ全体の設定に従う。",
    "注意: rebase はローカルのコミットの ID が変わります。push 済みのコミットがあるなら、false か pull.rebase のままが無難です。" },
  ["branch.<name>.pushRemote"] = { "このブランチを push するときの送り先リモートを決めます。",
    "fork して作業していて、pull は本家（upstream）から、push は自分の fork（origin）へ、というときに使います。",
    "未設定なら remote.pushDefault、それも無ければ上流のリモートへ送ります。" },
  ["pull.rebase"] = { "リポジトリ全体で、pull のときにマージの代わりに rebase するかを決めます。",
    "ブランチごとの設定（R / r）があれば、そちらが優先されます。",
    "注意: rebase はローカルのコミットの ID が変わります。" },
  ["remote.pushDefault"] = { "push の送り先リモートの、リポジトリ全体の既定を決めます。",
    "ブランチごとの pushRemote があれば、そちらが優先されます。" },
  ["neogit.baseBranch"] = { "Neogit が「基準になるブランチ」として扱うブランチを設定します（Neogit 独自の設定）。",
    "未設定なら master、なければ main が使われます。" },
  ["neogit.askSetPushDefault"] = { "最初のリモートを追加したとき、remote.pushDefault を設定するか確認するかを決めます（Neogit 独自の設定）。",
    "ask: 毎回確認 / ask-if-unset: 未設定のときだけ確認 / never: 確認しない。" },
  ["branch.autoSetupMerge"] = { "リモートブランチを元に新しいブランチを作るとき、上流ブランチを自動で設定するかを決めます。",
    "always: いつでも / true: リモートブランチを元にしたときだけ / simple: 名前が同じときだけ / inherit: 元のブランチの設定を引き継ぐ / false: 設定しない。",
    "未設定なら true です。" },
  ["branch.autoSetupRebase"] = { "上流ブランチを自動設定したとき、そのブランチの pull を rebase にするかを決めます。",
    "always: いつでも / remote: リモートブランチが元のとき / local: ローカルブランチが元のとき / never: しない。",
    "未設定なら never です。" },
}

M.args = {
  ["--ff-only"] = { "早送り（fast-forward）できる場合だけ取り込み、できなければ中止します。マージコミットを作りません。" },
  ["--rebase"] = { "マージの代わりに rebase で取り込みます。ローカルの未 push コミットを取り込んだ変更の後ろに付け直します。",
    "注意: ローカルのコミットの ID が変わります。" },
  ["--autostash"] = { "未コミットの変更を一時退避してから実行し、終わったら戻します。" },
  ["--tags"] = { "タグも一緒に取得／送信します。" },
  ["--force"] = { "リモートの履歴を強制的に上書きします。",
    "注意: 他人が push したコミットも消えます。通常は --force-with-lease を使ってください。" },
  ["--force-with-lease"] = { "自分が最後に見た状態からリモートが変わっていない場合だけ、強制的に上書きします。",
    "amend や rebase の後の push に使います。他人の更新があれば中止されるので --force より安全です。" },
  ["--no-verify"] = { "pre-commit / pre-push などのフックを実行しません。" },
  ["--dry-run"] = { "実際には送らず、何が送られるかだけ表示します。" },
  ["--set-upstream"] = { "送り先を現在のブランチの upstream として設定します。初回 push で使います。" },
  ["--follow-tags"] = { "送るコミットに付いている注釈付きタグも一緒に送ります。" },
  ["--all"] = { "Commit: 変更・削除された追跡ファイルを自動でステージしてからコミットします（未追跡は含まない）。",
    "Stash: 未追跡と無視ファイルも含めて退避します。" },
  ["--allow-empty"] = { "変更がなくてもコミットを作ります。" },
  ["--verbose"] = { "コミットメッセージのエディタに、コミットする差分を表示します。" },
  ["--reset-author"] = { "作者を自分に、作成日時を現在に置き換えます（amend 時など）。" },
  ["--author"] = { "コミットの作者を指定した人に変更します。" },
  ["--signoff"] = { "メッセージの末尾に Signed-off-by 行を追加します。" },
  ["--gpg-sign"] = { "GPG 鍵でコミットに署名します。" },
  ["--reuse-message"] = { "既存のコミットのメッセージをそのまま使います。" },
  ["--include-untracked"] = { "未追跡ファイルも退避します。" },
  ["--recurse-submodules"] = { "既存のブランチへ切り替えるとき、サブモジュールの中身も、そのブランチの状態に合わせて更新します。",
    "サブモジュールを使っていないリポジトリでは関係ありません。" },
}

local function title(item)
  if item.cli then
    return string.format("%s  %s (%s)", item.keys, item.description, item.cli)
  end
  return string.format("%s  %s", item.keys, item.description)
end

---@return {title: string, body: string[]}
function M.lookup(item)
  local body
  if item.kind == "action" then
    local popup = M.actions[item.popup] or {}
    body = popup[item.keys] or popup[item.description]
    if item.popup == "NeogitHelpPopup" then
      body = popup[item.description]
    end
  elseif item.kind == "config" then
    -- "branch.<ブランチ名>.xxx" はブランチ名の部分を <name> にして引く。
    local name = item.name or ""
    body = M.config[name]
    if not body then
      local setting = name:match("^branch%..+%.([^.]+)$")
      body = setting and M.config["branch.<name>." .. setting]
    end
  elseif item.cli then
    body = M.args[item.cli]
  end
  return { title = title(item), body = body or { "説明未登録: " .. (item.description or "") } }
end

return M
