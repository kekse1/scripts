# Copyright (c) 2018 Sebastian Kucharczyk <kuchen@kekse.biz>
# https://kekse.biz/ https://github.com/kekse1/scripts/
# v0.3.2
# 
# Copy this file to '/etc/profile.d/up2date.sh'!
#
# You just need to call `up2date`, rest is automatic (including OS detection).
# Supports Gentoo, Debian and Termux Linux (my all-time favorites ;-)
# 
# If `source`d as non-root, this file will be ignored (except on Termux).

# functions only for 'root'!
if [ `id -u` -ne 0 ]; then
	if [ ! -d "/data/data/com.termux/" ]; then
		return 1
	fi
fi

eol()
{
	local _lines=$1; [[ -z $_lines ]] && _lines=1
	local _string=''

	for(( i=0; i<_lines; ++i )); do
		_string+='\n'
	done

	echo -en "$_string"
}

os=""

OS()
{
	local _gentoo="`which emerge 2>/dev/null`"
	local _debian="`which apt 2>/dev/null`"
	local _termux="`which pkg 2>/dev/null`"

	if [ -z "$_gentoo" -a -z "$_debian" -a -z "$_termux" ]; then
		echo "You neither use 'Gentoo' Linux nor 'Debian' or 'Termux' Linux!" >&2
		return 1
	fi

	if [ -n "$_termux" ]; then
		os="termux"
	elif [ -n "$_gentoo" ]; then
		os="gentoo"
	elif [ -n "$_debian" ]; then
		os="debian"
	else
		os="unknown"
	fi

	if [ -d "/data/data/com.termux/" -a -z "$_termux" ]; then
		echo "Obviously you're using Termux, but it's not selected (\`pkg\` missing?)" >&2
		return 2
	fi

	export os
}

OS

up2date()
{
	case "$os" in
		gentoo)
			gentoo;;
		debian)
			debian;;
		termux)
			termux;;
		*)
			echo "Unknown Linux distribution!" >&2
			return 1
			;;
	esac

	firmwareUpdate

	eol 6
	echo -e "\n\nNow just call \`cfg\` to find updated configuration files.."
}

up2time()
{
	[ -n "$NO_NTP" ] && return
	eol 4

	local SERVER="de.pool.ntp.org"

	local _ntpdate="`which ntpdate 2>/dev/null`"
	local _hwclock="`which hwclock 2>/dev/null`"

	if [ -z "$_ntpdate" ]; then
		return 255
	fi

	$_ntpdate $SERVER || return 1

	if [ -n "$_hwclock" ]; then
		$_hwclock --systohc || return 2
	fi
}

up2file()
{
	[ -n "$NO_UPDATEDB" ] && return
	eol 4

	local _updatedb="`which updatedb 2>/dev/null`"

	if [ -z "$_updatedb" ]; then
		return 255
	fi

	$_updatedb || return 1
}

up2npm()
{
	[ -n "$NO_NPM" ] && return

	local _npm="`which npm 2>/dev/null`"

	if [ -z "$_npm" ]; then
		return 255
	fi

	eol 4
	$_npm install -g npm@latest || return 1
}

termux()
{
	up2time

	local _pkg="`which pkg 2>/dev/null`"
	local _apt="`which apt 2>/dev/null`"
	local _apt_file="`which apt-file 2>/dev/null`"

	if [ -z "$_pkg" ]; then
		if [ -z "$_apt" ]; then
			echo "Neither 'pkg' nor 'apt' found!" >&2
			return 255
		fi
	else
		eol 4
		$_pkg upgrade
	fi

	if [ -z "$NO_SYNC" ]; then
		if [ -n "$_apt" ]; then
			eol 4
			$_apt update || return 1
		fi

		if [ -n "$_apt_file" ]; then
			eol 4
			$_apt_file update || return 2
		fi
	fi

	if [ -n "$_pkg" ]; then
		eol 4
		$_pkg upgrade
	fi

	if [ -n "$_apt" ]; then
		eol 4
		$_apt full-upgrade || return 3

		eol 3
		$_apt autoremove --purge || return 4
		eol 2
		$_apt autoclean || return 5

		debianSweep || return 6
	fi

	up2npm
	up2file
}

debian()
{
	up2time

	local _apt="`which apt 2>/dev/null`"
	local _apt_file="`which apt-file 2>/dev/null`"

	if [ -z "$_apt" ]; then
		echo "'apt' is not installed!" >&2
		return 255
	fi

	if [ -z "$NO_SYNC" ]; then
		eol 4
		$_apt update || return 1

		if [ -n "$_apt_file" ]; then
			eol 2
			$_apt_file update || return 2
		fi
	fi

	eol 4
	$_apt full-upgrade || return 3

	eol 3
	$_apt autoremove --purge || return 4
	eol 2
	$_apt autoclean || return 5

	debianSweep || return 6

	up2npm
	up2file
}

gentoo()
{
	up2time

	local _emerge="`which emerge 2>/dev/null`"

	if [ -z "$_emerge" ]; then
		echo "'emerge' is not installed!" >&2
		return 255
	fi

	eol 4
	[ -z "$NO_SYNC" ] && ( $_emerge --sync || return 1 )

	eol 3
	$_emerge --ask --verbose --update --deep --newuse --with-bdeps=y --backtrack=32 @system @world || return 2

	eol 2
	$_emerge --ask --verbose @preserved-rebuild || return 3

	eol 2
        $_emerge --ask --verbose @module-rebuild || return 4

	eol 2
	[ -n "`which revdep-rebuild 2>/dev/null`" ] && ( revdep-rebuild || return 5 )

	eol 2
	[ -n "$WITH_MODULES" ] && ( $_emerge --ask --verbose @module-rebuild || return 6 )

	eol 3
	$_emerge --ask --depclean || return 7

	[ -z "$NO_CLEAN_DISTFILES" ] && rm -rf /usr/portage/distfiles/* 2>/dev/null

	up2npm
	up2file
}

cfg()
{
	gentooCfg()
	{
		find /etc/ -iname '._cfg*'
	}

	debianCfg()
	{
		find /etc/ -iname '*.dpkg*'
	}

	termuxCfg()
	{
		find /data/data/com.termux/files/usr/etc/ -iname '*.dpkg'
	}

	case "$os" in
		gentoo)
			eol 4
			gentooCfg;;
		debian)
			eol 4
			debianCfg;;
		termux)
			eol 4
			termuxCfg;;
		*)
			echo "Unknown Linux distribution!" >&2
			return 1
			;;
	esac
}

debianSweep()
{
	local _apt="`which apt 2>/dev/null`"
	[[ -z "$_apt" ]] && return 255
	eol 4

	$_apt purge ~c
	[[ $? -eq 0 ]] && return 0
	[[ -n "$NO_FALLBACK" ]] && return 1

	# untested *polyfill* ...
	local _dpkg="`which dpkg 2>/dev/null`"
	[[ -z "$_dpkg" ]] && return 254
	# .. here:
	$_dpkg --purge $($_dpkg -l | grep '^rc' | awk '{print $2}')
	return $?
}

firmwareUpdate()
{
	local _fwupdmgr="`which fwupdmgr 2>/dev/null`"
	[[ -z "$_fwupdmgr" ]] && return 0
	eol 4
	$_fwupdmgr refresh || return $?
	$_fwupdmgr get-updates
	$_fwupdmgr update || return $?
}


