# 被公開的 shell 工具與 tools/test.sh source：把本機設定檔裡「還沒設定」的變數補進環境。
# 優先順序（前面的先填，後面的只補還沒設的）：外層環境或命令列（包含空字串）→ <checkout>/tools/local.env（這份 checkout 專用）
# → 機器層級的檔 ${TAIKO_LOCAL_ENV:-${XDG_CONFIG_HOME:-$HOME/.config}/taiko-pocket/local.env}（所有 worktree 共用）。檔不存在就略過。
# 檔格式（範本：tools/local.env.example，檔本身不進版控）：一行一個 NAME=value，可有 export 前綴；
# 值可加一對單引號或雙引號；只展開開頭的 ~/ 或 $HOME/；空行與 # 開頭的行略過；看不懂的行印警告（檔名與行號）後略過。
# 沒加引號的值，空白後面的 # 起算行尾註解（a#b 與引號裡的 # 不動）；檔讀不到或 TAIKO_LOCAL_ENV 指到不存在的檔 → 印一行警告後略過。
# 不執行檔裡的任何東西（沒有 eval、不展開 $(…)）。
# taiko_require NAME 檢查變數有值；沒有就說明去哪裡設並回傳 2。
_taiko_load_env_file() {
	# 區域變數都加 _tk_ 前綴：檔裡的變數叫 name／line／file／val／n 時，不會被函式自己的區域變數吃掉。
	local _tk_file=$1 _tk_line _tk_name _tk_val _tk_n=0
	local _tk_dq='^"([^"]*)"([[:space:]]+#.*)?$' _tk_sq="^'([^']*)'([[:space:]]+#.*)?\$" _tk_cm='^(.*[^[:space:]])[[:space:]]+#.*$'
	[ -f "$_tk_file" ] || return 0
	if [ ! -r "$_tk_file" ]; then
		echo "env.sh: 讀不到 $_tk_file（沒有讀取權限），略過" >&2
		return 0
	fi
	while IFS= read -r _tk_line || [ -n "$_tk_line" ]; do
		_tk_n=$((_tk_n + 1))
		_tk_line=${_tk_line%$'\r'}
		_tk_line=${_tk_line#"${_tk_line%%[![:space:]]*}"}
		_tk_line=${_tk_line%"${_tk_line##*[![:space:]]}"}
		case $_tk_line in '' | '#'*) continue ;; esac
		_tk_line=${_tk_line#export[[:space:]]}
		_tk_line=${_tk_line#"${_tk_line%%[![:space:]]*}"}
		if [[ $_tk_line =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]]; then
			_tk_name=${BASH_REMATCH[1]}
			_tk_val=${BASH_REMATCH[2]}
			if [[ $_tk_val =~ $_tk_dq ]] || [[ $_tk_val =~ $_tk_sq ]]; then
				_tk_val=${BASH_REMATCH[1]}
			elif [[ $_tk_val =~ ^\"(.*)\"$ ]] || [[ $_tk_val =~ ^\'(.*)\'$ ]]; then
				_tk_val=${BASH_REMATCH[1]}
			else
				# 沒加引號的值：空白後面接 # 起的是行尾註解（a#b 這種 # 前面沒空白的不動）
				if [[ $_tk_val =~ $_tk_cm ]]; then
					_tk_val=${BASH_REMATCH[1]}
				elif [[ $_tk_val =~ ^[[:space:]]*# ]]; then
					_tk_val=
				fi
				_tk_val=${_tk_val%"${_tk_val##*[![:space:]]}"}
			fi
			case $_tk_val in
				'~' | '$HOME') _tk_val=${HOME:-} ;;
				'~/'*) _tk_val=${HOME:-}/${_tk_val#'~/'} ;;
				'$HOME/'*) _tk_val=${HOME:-}/${_tk_val#'$HOME/'} ;;
			esac
			if [ -z "${!_tk_name+x}" ]; then
				export "$_tk_name=$_tk_val"
			fi
		else
			echo "env.sh: $_tk_file:$_tk_n: 看不懂這行（要寫 NAME=value），略過：$_tk_line" >&2
		fi
	done <"$_tk_file"
}
if [ -n "${TAIKO_LOCAL_ENV:-}" ] && [ ! -f "$TAIKO_LOCAL_ENV" ]; then
	echo "env.sh: TAIKO_LOCAL_ENV=$TAIKO_LOCAL_ENV 不是檔案（路徑打錯？），略過" >&2
fi
_taiko_load_env_file "$(dirname "${BASH_SOURCE[0]}")/local.env"
_taiko_load_env_file "${TAIKO_LOCAL_ENV:-${XDG_CONFIG_HOME:-${HOME:-}/.config}/taiko-pocket/local.env}"
unset -f _taiko_load_env_file

taiko_require() {
	local _tk_name=$1
	if [ -z "${!_tk_name:-}" ]; then
		echo "$(basename "$0"): 沒有設 $_tk_name。請 export $_tk_name=...，或寫進 tools/local.env 或 ~/.config/taiko-pocket/local.env（範本：tools/local.env.example；已設的環境變數優先）。" >&2
		return 2
	fi
}
