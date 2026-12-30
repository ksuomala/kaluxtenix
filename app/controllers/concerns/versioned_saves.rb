# A request the browser gave up on can still arrive after a newer one, so each names the version it changes.
module VersionedSaves
  private
    def save_version(records, id)
      saved = write do
        record = records.find(id)
        latest = request.headers["X-Version"] == record.cache_version
        if latest
          yield record
          record.touch
        end
        response.set_header("X-Version", record.cache_version)
        latest
      end
      head saved ? :no_content : :conflict
    end
end
