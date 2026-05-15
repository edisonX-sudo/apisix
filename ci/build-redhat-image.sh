#!/usr/bin/env bash

set -euo pipefail

usage() {
    cat <<'EOF'
Usage:
  ./ci/build-redhat-image.sh package-rpm --version <version> [--dry-run]
  ./ci/build-redhat-image.sh print-dockerfile --version <version>
  ./ci/build-redhat-image.sh write-dockerfile --version <version> --output <path>
  ./ci/build-redhat-image.sh build-image --version <version> --image <image:tag-gl> --rpm-path <path> [--context-dir <path>] [--dry-run]
  ./ci/build-redhat-image.sh push-image --image <image:tag-gl> [--dry-run]
  ./ci/build-redhat-image.sh all --version <version> --image <image:tag-gl> --rpm-path <path> [--context-dir <path>] [--dry-run]
EOF
}

command=${1:-}
if [[ -z "$command" ]]; then
    usage
    exit 1
fi
shift

version=""
output=""
image=""
rpm_path=""
context_dir=""
dry_run=false

while [[ $# -gt 0 ]]; do
    case "$1" in
        --version)
            version=${2:-}
            shift 2
            ;;
        --output)
            output=${2:-}
            shift 2
            ;;
        --image)
            image=${2:-}
            shift 2
            ;;
        --rpm-path)
            rpm_path=${2:-}
            shift 2
            ;;
        --context-dir)
            context_dir=${2:-}
            shift 2
            ;;
        --dry-run)
            dry_run=true
            shift
            ;;
        *)
            echo "unknown argument: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ "$command" != "push-image" && -z "$version" ]]; then
    echo "--version is required" >&2
    exit 1
fi

require_gl_tag() {
    if [[ -z "$image" ]]; then
        echo "--image is required" >&2
        exit 1
    fi

    if [[ "$image" != *-gl ]]; then
        echo "image tag must end with -gl" >&2
        exit 1
    fi
}

rpm_name=""
package_cmd=""
if [[ -n "$version" ]]; then
    rpm_name="apisix-${version}-0.ubi8.6.x86_64.rpm"
    package_cmd="make package type=rpm app=apisix version=${version} checkout=release/${version} image_base=ubi image_tag=8.6 local_code_path=./apisix"
fi

ensure_context_dir() {
    if [[ -n "$context_dir" ]]; then
        return
    fi

    context_dir=$(mktemp -d)
}

dockerfile_path() {
    printf '%s/Dockerfile.redhat' "$context_dir"
}

staged_rpm_path() {
    printf '%s/%s' "$context_dir" "$rpm_name"
}

dockerfile_content() {
    cat <<EOF
FROM registry.access.redhat.com/ubi8/ubi:8.6

RUN yum install -y \
    hostname \
    git \
    sudo \
    procps \
    which \
    shadow-utils \
    && yum clean all

COPY ${rpm_name} /tmp/apisix.rpm

RUN mkdir -p /apisix /usr/local/apisix \
    && cd /apisix \
    && rpm -iv --prefix=/apisix /tmp/apisix.rpm \
    && rm -rf /apisix/deps || true \
    && if [ -d /apisix/usr/bin ]; then mv /apisix/usr/bin/* /usr/bin/; fi \
    && if [ -d /apisix/usr/local/apisix ]; then cp -a /apisix/usr/local/apisix/. /usr/local/apisix/; fi

WORKDIR /usr/local/apisix

EXPOSE 9080 9443 9180

CMD ["apisix", "start"]
EOF
}

run_or_print() {
    local cmd="$1"
    if $dry_run; then
        printf '%s\n' "$cmd"
    else
        eval "$cmd"
    fi
}

build_image() {
    require_gl_tag

    if [[ -z "$rpm_path" ]]; then
        echo "--rpm-path is required" >&2
        exit 1
    fi

    ensure_context_dir

    local dockerfile
    local staged_rpm
    dockerfile=$(dockerfile_path)
    staged_rpm=$(staged_rpm_path)

    run_or_print "mkdir -p \"$context_dir\""
    run_or_print "cp \"$rpm_path\" \"$staged_rpm\""

    if $dry_run; then
        printf '%s\n' "cat > \"$dockerfile\" <<'EOF'"
        dockerfile_content
        printf '%s\n' "EOF"
    else
        dockerfile_content > "$dockerfile"
    fi

    run_or_print "docker build -f \"$dockerfile\" -t \"$image\" \"$context_dir\""
}

push_image() {
    require_gl_tag
    run_or_print "docker push \"$image\""
}

case "$command" in
    package-rpm)
        if $dry_run; then
            printf '%s\n' "$package_cmd"
            exit 0
        fi

        git clone --depth 1 https://github.com/api7/apisix-build-tools.git
        mkdir ./apisix-build-tools/apisix
        for dir in $(ls | grep -v '^apisix-build-tools$'); do
            cp -r "$dir" ./apisix-build-tools/apisix/
        done
        (cd apisix-build-tools && eval "$package_cmd")
        ;;
    print-dockerfile)
        dockerfile_content
        ;;
    write-dockerfile)
        if [[ -z "$output" ]]; then
            echo "--output is required" >&2
            exit 1
        fi
        dockerfile_content > "$output"
        ;;
    build-image)
        build_image
        ;;
    push-image)
        push_image
        ;;
    all)
        if $dry_run; then
            printf '%s\n' "$package_cmd"
        else
            git clone --depth 1 https://github.com/api7/apisix-build-tools.git
            mkdir ./apisix-build-tools/apisix
            for dir in $(ls | grep -v '^apisix-build-tools$'); do
                cp -r "$dir" ./apisix-build-tools/apisix/
            done
            (cd apisix-build-tools && eval "$package_cmd")
        fi
        build_image
        push_image
        ;;
    *)
        echo "unknown command: $command" >&2
        usage >&2
        exit 1
        ;;
esac
