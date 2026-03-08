#!/usr/bin/env bash
# ================================================================
#   ███████╗███████╗██████╗ ██╗   ██╗███████╗██████╗ ███████╗██████╗ ██╗   ██╗
#   ██╔════╝██╔════╝██╔══██╗██║   ██║██╔════╝██╔══██╗██╔════╝██╔══██╗╚██╗ ██╔╝
#   ███████╗█████╗  ██████╔╝██║   ██║█████╗  ██████╔╝███████╗██████╔╝ ╚████╔╝
#   ╚════██║██╔══╝  ██╔══██╗╚██╗ ██╔╝██╔══╝  ██╔══██╗╚════██║██╔═══╝   ╚██╔╝
#   ███████║███████╗██║  ██║ ╚████╔╝ ███████╗██║  ██║███████║██║        ██║
#   ╚══════╝╚══════╝╚═╝  ╚═╝  ╚═══╝  ╚══════╝╚═╝  ╚═╝╚══════╝╚═╝        ╚═╝
#
#   ServerSpy v1.0 — by masaudsec | masaudsec.com
#   Full server fingerprinting: IP, tech stack, CDN, WAF, headers & more
# ================================================================

# ── Colors ──────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
WHITE='\033[1;37m'
GRAY='\033[0;37m'
BOLD='\033[1m'
NC='\033[0m'

# ── Config ──────────────────────────────────────────────────────
OUTPUT_DIR="serverspy_results"
TIMEOUT=10

# ── Banner ──────────────────────────────────────────────────────
banner() {
    echo -e "${CYAN}"
    echo "  ┌──────────────────────────────────────────────────┐"
    echo "  │  🕵️  ServerSpy v1.0 — masaudsec.com              │"
    echo "  │  Full Server Fingerprinting Tool                  │"
    echo "  └──────────────────────────────────────────────────┘"
    echo -e "${NC}"
}

# ── Usage ────────────────────────────────────────────────────────
usage() {
    echo -e "${WHITE}Usage:${NC}"
    echo -e "  ${GREEN}./serverspy.sh${NC} <target>          ${GRAY}# single domain${NC}"
    echo -e "  ${GREEN}./serverspy.sh${NC} -l targets.txt    ${GRAY}# list of domains${NC}"
    echo ""
    echo -e "${WHITE}Examples:${NC}"
    echo -e "  ./serverspy.sh example.com"
    echo -e "  ./serverspy.sh https://example.com"
    echo -e "  ./serverspy.sh -l domains.txt"
    exit 1
}

# ── Dependency Installer ─────────────────────────────────────────
install_tools() {
    echo -e "${YELLOW}[*] Checking required tools...${NC}"
    
    TOOLS=("curl" "wget" "dig" "nslookup" "whois" "nmap" "whatweb" "host" "traceroute")
    MISSING=()

    for tool in "${TOOLS[@]}"; do
        if ! command -v "$tool" &>/dev/null; then
            MISSING+=("$tool")
        fi
    done

    if [ ${#MISSING[@]} -eq 0 ]; then
        echo -e "${GREEN}[✓] All tools already installed${NC}"
        return
    fi

    echo -e "${YELLOW}[*] Installing missing tools: ${MISSING[*]}${NC}"

    # Detect OS
    if command -v apt-get &>/dev/null; then
        sudo apt-get update -qq
        for tool in "${MISSING[@]}"; do
            case "$tool" in
                "dig"|"nslookup"|"host") sudo apt-get install -y -qq dnsutils ;;
                "whatweb") sudo apt-get install -y -qq whatweb ;;
                "nmap") sudo apt-get install -y -qq nmap ;;
                "whois") sudo apt-get install -y -qq whois ;;
                "traceroute") sudo apt-get install -y -qq traceroute ;;
                *) sudo apt-get install -y -qq "$tool" ;;
            esac
        done
    elif command -v pacman &>/dev/null; then
        for tool in "${MISSING[@]}"; do
            case "$tool" in
                "dig"|"nslookup"|"host") sudo pacman -S --noconfirm bind ;;
                *) sudo pacman -S --noconfirm "$tool" ;;
            esac
        done
    elif command -v brew &>/dev/null; then
        for tool in "${MISSING[@]}"; do
            brew install "$tool" 2>/dev/null
        done
    else
        echo -e "${RED}[!] Cannot auto-install. Please install manually: ${MISSING[*]}${NC}"
    fi

    echo -e "${GREEN}[✓] Tools ready${NC}"
}

# ── Clean Target ─────────────────────────────────────────────────
clean_target() {
    local t="$1"
    # Remove protocol
    t="${t#http://}"
    t="${t#https://}"
    # Remove trailing slash and path
    t="${t%%/*}"
    echo "$t"
}

# ── Section Header ───────────────────────────────────────────────
section() {
    echo ""
    echo -e "${BLUE}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}${BOLD}  $1${NC}"
    echo -e "${BLUE}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
}

# ── Print Result ─────────────────────────────────────────────────
result() {
    echo -e "  ${GREEN}[+]${NC} ${WHITE}$1:${NC} ${CYAN}$2${NC}"
}

info() {
    echo -e "  ${YELLOW}[i]${NC} $1"
}

# ── 1. DNS Resolution ────────────────────────────────────────────
dns_lookup() {
    local domain="$1"
    section "📡 DNS Resolution"

    # A Record (IPv4)
    local ipv4
    ipv4=$(dig +short A "$domain" 2>/dev/null | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | head -5)
    if [ -n "$ipv4" ]; then
        result "IPv4 Address(es)" "$ipv4"
        echo "$ipv4" | while read -r ip; do
            echo "  ${GRAY}  → $ip${NC}"
        done
    else
        info "No A record found"
    fi

    # AAAA Record (IPv6)
    local ipv6
    ipv6=$(dig +short AAAA "$domain" 2>/dev/null | head -3)
    [ -n "$ipv6" ] && result "IPv6 Address" "$ipv6"

    # CNAME
    local cname
    cname=$(dig +short CNAME "$domain" 2>/dev/null)
    [ -n "$cname" ] && result "CNAME" "$cname"

    # MX Records
    local mx
    mx=$(dig +short MX "$domain" 2>/dev/null | head -3)
    [ -n "$mx" ] && result "MX Records" "$mx"

    # NS Records
    local ns
    ns=$(dig +short NS "$domain" 2>/dev/null | head -3)
    [ -n "$ns" ] && result "Nameservers" "$ns"

    # TXT Records (SPF/DMARC)
    local txt
    txt=$(dig +short TXT "$domain" 2>/dev/null | head -3)
    [ -n "$txt" ] && result "TXT Records" "$txt"

    # SOA
    local soa
    soa=$(dig +short SOA "$domain" 2>/dev/null)
    [ -n "$soa" ] && result "SOA" "$soa"

    # Reverse DNS
    local first_ip
    first_ip=$(dig +short A "$domain" 2>/dev/null | grep -E '^[0-9]+' | head -1)
    if [ -n "$first_ip" ]; then
        local rdns
        rdns=$(dig +short -x "$first_ip" 2>/dev/null)
        [ -n "$rdns" ] && result "Reverse DNS (PTR)" "$rdns"
    fi

    echo "$first_ip"
}

# ── 2. WHOIS & ASN ───────────────────────────────────────────────
whois_lookup() {
    local domain="$1"
    local ip="$2"
    section "🏢 WHOIS & ASN Info"

    # Domain WHOIS
    if command -v whois &>/dev/null; then
        local registrar org country created expires
        local whois_data
        whois_data=$(whois "$domain" 2>/dev/null)

        registrar=$(echo "$whois_data" | grep -i "registrar:" | head -1 | cut -d: -f2- | xargs)
        org=$(echo "$whois_data" | grep -i "org-name\|organization\|registrant org" | head -1 | cut -d: -f2- | xargs)
        country=$(echo "$whois_data" | grep -i "registrant country\|country:" | head -1 | cut -d: -f2- | xargs)
        created=$(echo "$whois_data" | grep -i "creation date\|created:" | head -1 | cut -d: -f2- | xargs)
        expires=$(echo "$whois_data" | grep -i "expiry date\|expires:" | head -1 | cut -d: -f2- | xargs)

        [ -n "$registrar" ] && result "Registrar" "$registrar"
        [ -n "$org" ] && result "Organization" "$org"
        [ -n "$country" ] && result "Country" "$country"
        [ -n "$created" ] && result "Created" "$created"
        [ -n "$expires" ] && result "Expires" "$expires"
    fi

    # IP WHOIS / ASN
    if [ -n "$ip" ]; then
        local asn_info
        asn_info=$(curl -s --max-time "$TIMEOUT" "https://ipinfo.io/$ip/json" 2>/dev/null)
        if [ -n "$asn_info" ]; then
            local asn org_ip isp city region country_ip
            asn=$(echo "$asn_info" | grep -o '"org": *"[^"]*"' | cut -d'"' -f4)
            city=$(echo "$asn_info" | grep -o '"city": *"[^"]*"' | cut -d'"' -f4)
            region=$(echo "$asn_info" | grep -o '"region": *"[^"]*"' | cut -d'"' -f4)
            country_ip=$(echo "$asn_info" | grep -o '"country": *"[^"]*"' | cut -d'"' -f4)
            local hostname_ip
            hostname_ip=$(echo "$asn_info" | grep -o '"hostname": *"[^"]*"' | cut -d'"' -f4)

            [ -n "$asn" ] && result "ASN / ISP" "$asn"
            [ -n "$city" ] && result "Location" "$city, $region, $country_ip"
            [ -n "$hostname_ip" ] && result "IP Hostname" "$hostname_ip"
        fi
    fi
}

# ── 3. HTTP Headers (curl) ───────────────────────────────────────
http_headers() {
    local domain="$1"
    section "🌐 HTTP Headers Analysis"

    for proto in https http; do
        local url="${proto}://${domain}"
        local headers
        headers=$(curl -s -I -L --max-time "$TIMEOUT" \
            -H "User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36" \
            "$url" 2>/dev/null)

        if [ -z "$headers" ]; then continue; fi

        info "Protocol: ${proto^^}"

        # Server header
        local server
        server=$(echo "$headers" | grep -i "^server:" | head -1 | cut -d: -f2- | xargs)
        [ -n "$server" ] && result "Server" "$server"

        # X-Powered-By
        local powered
        powered=$(echo "$headers" | grep -i "^x-powered-by:" | head -1 | cut -d: -f2- | xargs)
        [ -n "$powered" ] && result "X-Powered-By" "$powered"

        # Via
        local via
        via=$(echo "$headers" | grep -i "^via:" | head -1 | cut -d: -f2- | xargs)
        [ -n "$via" ] && result "Via (Proxy/CDN)" "$via"

        # CDN Detection
        local cdn=""
        echo "$headers" | grep -qi "cloudflare" && cdn="Cloudflare"
        echo "$headers" | grep -qi "x-amz-cf-id\|cloudfront" && cdn="AWS CloudFront"
        echo "$headers" | grep -qi "x-fastly\|fastly" && cdn="Fastly"
        echo "$headers" | grep -qi "x-akamai\|akamaiedge" && cdn="Akamai"
        echo "$headers" | grep -qi "x-cache.*sucuri\|sucuri" && cdn="Sucuri"
        echo "$headers" | grep -qi "x-cdn.*imperva\|imperva" && cdn="Imperva"
        echo "$headers" | grep -qi "netlify" && cdn="Netlify"
        echo "$headers" | grep -qi "x-vercel\|vercel" && cdn="Vercel"
        echo "$headers" | grep -qi "x-github\|github" && cdn="GitHub Pages"
        [ -n "$cdn" ] && result "CDN Detected" "${YELLOW}$cdn${NC}"

        # WAF Detection
        local waf=""
        echo "$headers" | grep -qi "cf-ray" && waf="Cloudflare WAF"
        echo "$headers" | grep -qi "x-sucuri-id" && waf="Sucuri WAF"
        echo "$headers" | grep -qi "x-fw-hash\|fortigate" && waf="Fortinet WAF"
        echo "$headers" | grep -qi "x-protected-by.*snapchat\|x-akamai-transformed" && waf="Akamai WAF"
        echo "$headers" | grep -qi "x-waf-\|mod_security\|modsecurity" && waf="ModSecurity WAF"
        [ -n "$waf" ] && result "WAF Detected" "${RED}$waf${NC}"

        # Framework/CMS clues
        local cms=""
        echo "$headers" | grep -qi "x-drupal" && cms="Drupal"
        echo "$headers" | grep -qi "x-wordpress\|wp-" && cms="WordPress"
        echo "$headers" | grep -qi "x-shopify" && cms="Shopify"
        echo "$headers" | grep -qi "x-joomla\|joomla" && cms="Joomla"
        [ -n "$cms" ] && result "CMS Hint" "$cms"

        # Security Headers check
        echo ""
        info "Security Headers:"
        echo "$headers" | grep -qi "strict-transport-security" \
            && echo -e "    ${GREEN}[✓]${NC} HSTS" \
            || echo -e "    ${RED}[✗]${NC} HSTS Missing"

        echo "$headers" | grep -qi "content-security-policy" \
            && echo -e "    ${GREEN}[✓]${NC} CSP" \
            || echo -e "    ${RED}[✗]${NC} CSP Missing"

        echo "$headers" | grep -qi "x-frame-options" \
            && echo -e "    ${GREEN}[✓]${NC} X-Frame-Options" \
            || echo -e "    ${RED}[✗]${NC} X-Frame-Options Missing"

        echo "$headers" | grep -qi "x-content-type-options" \
            && echo -e "    ${GREEN}[✓]${NC} X-Content-Type-Options" \
            || echo -e "    ${RED}[✗]${NC} X-Content-Type-Options Missing"

        echo "$headers" | grep -qi "referrer-policy" \
            && echo -e "    ${GREEN}[✓]${NC} Referrer-Policy" \
            || echo -e "    ${RED}[✗]${NC} Referrer-Policy Missing"

        echo "$headers" | grep -qi "permissions-policy\|feature-policy" \
            && echo -e "    ${GREEN}[✓]${NC} Permissions-Policy" \
            || echo -e "    ${RED}[✗]${NC} Permissions-Policy Missing"

        # HTTP Status
        local status
        status=$(echo "$headers" | grep "^HTTP" | tail -1 | awk '{print $2}')
        [ -n "$status" ] && result "HTTP Status" "$status"

        # Cookies
        local cookies
        cookies=$(echo "$headers" | grep -i "^set-cookie:" | head -3)
        if [ -n "$cookies" ]; then
            result "Cookies Set" "$(echo "$cookies" | wc -l) cookie(s)"
            echo "$cookies" | grep -qi "httponly" && echo -e "    ${GREEN}[✓]${NC} HttpOnly flag" || echo -e "    ${RED}[✗]${NC} HttpOnly Missing"
            echo "$cookies" | grep -qi "secure" && echo -e "    ${GREEN}[✓]${NC} Secure flag" || echo -e "    ${RED}[✗]${NC} Secure flag Missing"
            echo "$cookies" | grep -qi "samesite" && echo -e "    ${GREEN}[✓]${NC} SameSite flag" || echo -e "    ${RED}[✗]${NC} SameSite flag Missing"
        fi

        # All raw headers (verbose)
        echo ""
        info "Raw Headers:"
        echo "$headers" | grep -v "^$" | while read -r line; do
            echo -e "    ${GRAY}$line${NC}"
        done

        break  # Use first working protocol
    done
}

# ── 4. WhatWeb Tech Stack ────────────────────────────────────────
whatweb_scan() {
    local domain="$1"
    section "🔍 Technology Stack (WhatWeb)"

    if command -v whatweb &>/dev/null; then
        local output
        output=$(whatweb --color=never -a 3 "https://$domain" 2>/dev/null \
                 || whatweb --color=never -a 3 "http://$domain" 2>/dev/null)

        if [ -n "$output" ]; then
            echo "$output" | tr ',' '\n' | while read -r line; do
                line=$(echo "$line" | xargs)
                [ -n "$line" ] && echo -e "  ${GREEN}[+]${NC} ${CYAN}$line${NC}"
            done
        else
            info "WhatWeb returned no results"
        fi
    else
        info "WhatWeb not available — skipping"
    fi
}

# ── 5. SSL/TLS Certificate ───────────────────────────────────────
ssl_info() {
    local domain="$1"
    section "🔒 SSL/TLS Certificate"

    local ssl_data
    ssl_data=$(echo | timeout "$TIMEOUT" openssl s_client -connect "${domain}:443" \
        -servername "$domain" 2>/dev/null | openssl x509 -noout -text 2>/dev/null)

    if [ -n "$ssl_data" ]; then
        local subject issuer valid_from valid_to san
        subject=$(echo "$ssl_data" | grep "Subject:" | head -1 | xargs)
        issuer=$(echo "$ssl_data" | grep "Issuer:" | head -1 | xargs)
        valid_from=$(echo "$ssl_data" | grep "Not Before" | head -1 | cut -d: -f2- | xargs)
        valid_to=$(echo "$ssl_data" | grep "Not After" | head -1 | cut -d: -f2- | xargs)
        san=$(echo "$ssl_data" | grep -A1 "Subject Alternative Name" | tail -1 | xargs)

        [ -n "$subject" ] && result "Subject" "$subject"
        [ -n "$issuer" ] && result "Issuer (CA)" "$issuer"
        [ -n "$valid_from" ] && result "Valid From" "$valid_from"
        [ -n "$valid_to" ] && result "Valid To" "$valid_to"
        [ -n "$san" ] && result "SANs (subdomains)" "${san:0:200}..."

        # TLS Version
        local tls_ver
        tls_ver=$(echo | timeout "$TIMEOUT" openssl s_client -connect "${domain}:443" \
            -servername "$domain" 2>/dev/null | grep "Protocol" | head -1 | xargs)
        [ -n "$tls_ver" ] && result "TLS Version" "$tls_ver"
    else
        info "SSL/TLS not available or port 443 closed"
    fi
}

# ── 6. Port Scan (nmap) ──────────────────────────────────────────
port_scan() {
    local ip="$1"
    local domain="$2"
    section "🔌 Port Scan (Common Web Ports)"

    if command -v nmap &>/dev/null && [ -n "$ip" ]; then
        info "Scanning top web ports on $ip ..."
        local nmap_out
        nmap_out=$(nmap -sV -T4 --open -p 80,443,8080,8443,8000,8888,3000,3001,4000,5000,9000,9001 \
            "$ip" 2>/dev/null)

        echo "$nmap_out" | grep "^[0-9]" | while read -r line; do
            echo -e "  ${GREEN}[+]${NC} ${CYAN}$line${NC}"
        done

        # OS detection hint
        local os_hint
        os_hint=$(echo "$nmap_out" | grep -i "OS\|linux\|windows\|ubuntu\|centos\|debian" | head -2)
        [ -n "$os_hint" ] && result "OS Hint" "$os_hint"
    else
        info "nmap not available or no IP — skipping port scan"
    fi
}

# ── 7. Shodan/Censys (passive, no API) ──────────────────────────
passive_intel() {
    local domain="$1"
    local ip="$2"
    section "📊 Passive Intelligence"

    # HackerTarget reverse IP
    if [ -n "$ip" ]; then
        local reverse_hosts
        reverse_hosts=$(curl -s --max-time "$TIMEOUT" \
            "https://api.hackertarget.com/reverseiplookup/?q=$ip" 2>/dev/null | head -10)
        if [ -n "$reverse_hosts" ] && ! echo "$reverse_hosts" | grep -qi "error\|limit"; then
            result "Reverse IP Hosts" "$(echo "$reverse_hosts" | wc -l) domains on same IP"
            echo "$reverse_hosts" | head -5 | while read -r h; do
                echo -e "    ${GRAY}→ $h${NC}"
            done
        fi
    fi

    # crt.sh certificate transparency
    local crt_data
    crt_data=$(curl -s --max-time "$TIMEOUT" \
        "https://crt.sh/?q=%25.$domain&output=json" 2>/dev/null \
        | grep -o '"name_value":"[^"]*"' \
        | cut -d'"' -f4 \
        | sort -u | head -10)

    if [ -n "$crt_data" ]; then
        result "crt.sh Subdomains" "$(echo "$crt_data" | wc -l) found"
        echo "$crt_data" | while read -r sub; do
            echo -e "    ${GRAY}→ $sub${NC}"
        done
    fi

    # SecurityTrails-like (free)
    local st_data
    st_data=$(curl -s --max-time "$TIMEOUT" \
        "https://api.hackertarget.com/hostsearch/?q=$domain" 2>/dev/null | head -10)
    if [ -n "$st_data" ] && ! echo "$st_data" | grep -qi "error\|limit"; then
        result "HackerTarget Subdomains" ""
        echo "$st_data" | while read -r line; do
            echo -e "    ${GRAY}→ $line${NC}"
        done
    fi
}

# ── 8. Traceroute ────────────────────────────────────────────────
trace_route() {
    local domain="$1"
    section "🛣️  Traceroute (Network Path)"

    if command -v traceroute &>/dev/null; then
        info "Tracing route to $domain (max 10 hops)..."
        traceroute -m 10 -w 2 "$domain" 2>/dev/null | while read -r line; do
            echo -e "  ${GRAY}$line${NC}"
        done
    else
        info "traceroute not available — skipping"
    fi
}

# ── 9. Robots & Sitemap ──────────────────────────────────────────
robots_sitemap() {
    local domain="$1"
    section "🤖 Robots.txt & Sitemap"

    # robots.txt
    local robots
    robots=$(curl -s --max-time "$TIMEOUT" \
        -H "User-Agent: Mozilla/5.0" \
        "https://$domain/robots.txt" 2>/dev/null \
        || curl -s --max-time "$TIMEOUT" "http://$domain/robots.txt" 2>/dev/null)

    if echo "$robots" | grep -qi "user-agent\|disallow\|allow"; then
        result "robots.txt" "Found"
        echo "$robots" | grep -i "disallow:\|sitemap:" | while read -r line; do
            echo -e "    ${CYAN}$line${NC}"
        done
    else
        info "robots.txt: Not found or empty"
    fi

    # Sitemap
    local sitemap
    sitemap=$(curl -s --max-time "$TIMEOUT" \
        -H "User-Agent: Mozilla/5.0" \
        "https://$domain/sitemap.xml" 2>/dev/null | head -5)
    echo "$sitemap" | grep -qi "<?xml\|urlset\|sitemapindex" \
        && result "sitemap.xml" "Found" \
        || info "sitemap.xml: Not found"
}

# ── 10. Final Summary ────────────────────────────────────────────
summary() {
    local domain="$1"
    local ip="$2"
    local outfile="$3"

    echo ""
    echo -e "${MAGENTA}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${MAGENTA}${BOLD}  📋 SCAN COMPLETE: $domain${NC}"
    echo -e "${MAGENTA}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "  ${WHITE}Target:${NC} $domain"
    echo -e "  ${WHITE}IP:${NC} $ip"
    echo -e "  ${WHITE}Results saved:${NC} $outfile"
    echo -e "  ${WHITE}Time:${NC} $(date)"
    echo ""
}

# ── Main Scan Function ───────────────────────────────────────────
scan_target() {
    local raw_target="$1"
    local domain
    domain=$(clean_target "$raw_target")

    echo ""
    echo -e "${WHITE}${BOLD}╔══════════════════════════════════════════════════╗${NC}"
    echo -e "${WHITE}${BOLD}║  🎯 Target: $domain${NC}"
    echo -e "${WHITE}${BOLD}╚══════════════════════════════════════════════════╝${NC}"

    # Output file
    mkdir -p "$OUTPUT_DIR"
    local outfile="${OUTPUT_DIR}/${domain}_$(date +%Y%m%d_%H%M%S).txt"

    # Run all modules, tee to file
    {
        # DNS (also returns IP)
        local ip
        ip=$(dns_lookup "$domain" | tail -1)

        whois_lookup "$domain" "$ip"
        http_headers "$domain"
        whatweb_scan "$domain"
        ssl_info "$domain"
        port_scan "$ip" "$domain"
        passive_intel "$domain" "$ip"
        trace_route "$domain"
        robots_sitemap "$domain"
        summary "$domain" "$ip" "$outfile"

    } 2>&1 | tee "$outfile"

    echo -e "${GREEN}[✓] Results saved to: ${WHITE}$outfile${NC}"
}

# ── Entry Point ──────────────────────────────────────────────────
main() {
    banner

    if [ "$#" -eq 0 ]; then
        usage
    fi

    # Install tools first
    install_tools

    if [ "$1" == "-l" ]; then
        # List mode
        if [ -z "$2" ] || [ ! -f "$2" ]; then
            echo -e "${RED}[!] File not found: $2${NC}"
            usage
        fi
        local total
        total=$(wc -l < "$2")
        local count=0
        while IFS= read -r target || [ -n "$target" ]; do
            [ -z "$target" ] && continue
            count=$((count + 1))
            echo -e "\n${YELLOW}[${count}/${total}] Scanning: $target${NC}"
            scan_target "$target"
        done < "$2"
    else
        # Single target
        scan_target "$1"
    fi
}

main "$@"
