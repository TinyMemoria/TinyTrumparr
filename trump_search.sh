#!/bin/sh

set -u

echo "Starting search at $(date)"

#return a list of hashes for torrents that match the search criteria else exit
hashes=$(rtcontrol -U "$RTORRENT_RPC" -q \
    'message=*Trump*' 'label=radarr' is_complete=y -o hash) || {
    status=$?
    [ "$status" -eq 44 ] && exit 0 # No matching torrents
    printf 'rtcontrol query failed (exit %s)\n%s\n' "$status" "$hashes" >&2
    exit "$status"
}

#loop hashes, delete movie files and torrent, and start a new search
printf '%s\n' "$hashes" | while IFS= read -r hash; do
    echo "Processing hash: $hash"
    curl -sSf -H "X-Api-Key: $RADARR_API_KEY" "$RADARR_URL/api/v3/history?downloadId=$hash" \
    | jq -r '.records[]? | "\(.data.fileId // "") \(.movieId // "")"' \
    | while read -r fileId movieId; do
        [ -n "$fileId" ] \
        && curl -sSf -o /dev/null -X DELETE -H "X-Api-Key: $RADARR_API_KEY" "$RADARR_URL/api/v3/moviefile/$fileId" \
        && echo "Deleted moviefile with ID: $fileId"
        [ -n "$movieId" ] \
        && curl -sSf -o /dev/null -X POST -H "X-Api-Key: $RADARR_API_KEY" -H "Content-Type: application/json" -d "{\"name\":\"MoviesSearch\",\"movieIds\":[$movieId]}" "$RADARR_URL/api/v3/command" \
        && echo "Triggered MoviesSearch for movie ID: $movieId"
        done
    #delete the torrent and its data from rtorrent
    rtcontrol -U "$RTORRENT_RPC" -q "hash=$hash" --cull --yes \
    && echo "Deleted torrent with hash: $hash"
done
