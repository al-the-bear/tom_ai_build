/* spec_release_folder — a release folder created from its base release's
 * folder (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI; the
 * release document `PRM`, `tom_specs_model_rules.md` §2.7).
 *
 * createReleaseFolder is pure: it takes the base folder's documents and its
 * `PRM` as data and answers what the new folder holds — every base document
 * with its heading change ids stripped, and a new `PRM` with its release part
 * filled in and the base's open state carried over. Reading and writing the
 * files is the caller's (`tomspecs :spec-release-create`).
 *
 * A port of the Dart reference `release/spec_release_folder.dart`. */
#ifndef SPEC_RELEASE_FOLDER_HPP
#define SPEC_RELEASE_FOLDER_HPP

#include <exception>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "spec_document.hpp"
#include "spec_release.hpp"

namespace som {

class SpecModel;
class SpecSchemaResolver;

/* Why a release folder is not created, in the order the checks run. */
enum class SpecReleaseFolderRefusalCode {
  /* The kind is none of the release kinds. */
  KindInvalid,
  /* No product is named. */
  ProductMissing,
  /* The version is not semantic. */
  VersionInvalid,
  /* The initial development has no base. */
  InitialWithBase,
  /* A release other than the initial development needs its base. */
  BaseMissing,
  /* The base's release document holds no release (`PRM`). */
  BasePrmInvalid,
  /* The base is a release of another product. */
  ProductMismatch,
  /* The base is not released; a withdrawn release is never a base. */
  BaseNotReleased,
  /* The base's version is not semantic. */
  BaseVersionInvalid,
  /* The version is not above the base's. */
  VersionNotAbove,
  /* The part of the version that rises does not fit the kind. */
  VersionBump,
  /* Another release of the product has the version. */
  VersionUsed,
  /* A release that is not an emergency is in work on the line already. */
  LineInWork,
  /* The base's documents do not form a document set. */
  BaseDocuments,
  /* The base's dependency changes do not read. */
  BaseDependencyChanges
};

/* The code's name (`kindInvalid`, …). */
const char* specReleaseFolderRefusalCodeName(SpecReleaseFolderRefusalCode code);

/* A release folder createReleaseFolder does not create. */
class SpecReleaseFolderRefusal : public std::exception {
public:
  SpecReleaseFolderRefusal(SpecReleaseFolderRefusalCode code,
                           std::string message, SpecOptStr concerns = {},
                           SpecOptStr set = {});

  /* Why. */
  SpecReleaseFolderRefusalCode code;
  /* What it concerns, when one thing: a version, a release document's name,
   * a document's name. */
  SpecOptStr concerns;
  /* The refusal of the base's document set (its canonical JSON), for
   * BaseDocuments. */
  SpecOptStr set;
  /* What is wrong, in words. */
  std::string message;

  /* `{code, concerns, set, message}`. */
  std::string toJson() const;
  const char* what() const noexcept override { return what_.c_str(); }

private:
  std::string what_;
};

/* The base release of a new release folder: its documents and its `PRM`. */
struct SpecReleaseFolderBase {
  /* The base's documents by file name, in the order read; the files of one
   * root are fragments of one document. */
  std::vector<std::pair<std::string, SpecDocument>> documents;
  /* The file name of the base's release document. */
  std::string prmName;
  /* The base's release document. */
  SpecDocument prm;
};

/* What a new release folder holds, as createReleaseFolder answers it. */
struct SpecReleaseFolder {
  /* The file name of the new release document. */
  std::string prmName;
  /* The new release document. */
  SpecDocument prm;
  /* The documents, by the base's file names in the base's order, each with
   * its heading change ids stripped. */
  std::vector<std::pair<std::string, SpecDocument>> documents;
  /* Per document, the paths whose heading change ids were stripped, sorted;
   * a document that held none is left out. */
  std::vector<std::pair<std::string, std::vector<std::string>>> stripped;
  /* The release part written: product, version, kind, line, status, base
   * (nullopt for the initial development). */
  std::vector<std::pair<std::string, SpecOptStr>> release;
  /* The base's dependency changes carried over (not completed nor cancelled)
   * and left behind, by id, in entry order. */
  std::vector<std::string> carriedDependencyChanges, leftDependencyChanges;
  /* The base's synchronization points carried over (`open`, `differences`)
   * and left behind, by id, in list order. */
  std::vector<std::string> carriedSyncPoints, leftSyncPoints;
  /* The base's providers, carried over with their ids, in list order. */
  std::vector<std::string> carriedProviders;

  /* The value of the release field `key`, or nullopt. */
  SpecOptStr releaseField(const std::string& key) const;
  /* The canonical JSON form (without the documents). */
  std::string toJson() const;
};

/* The dependency change statuses of a finished change: it is not carried
 * over. */
const std::vector<std::string>& kFinishedDependencyChangeStatuses();
/* The synchronization point states of a point not yet reached: it is carried
 * over. */
const std::vector<std::string>& kOpenSyncPointStates();
/* The author a new `PRM`'s first revision entry names when the caller names
 * none. */
extern const char* const kReleaseFolderAuthor;
/* The status a new release folder's `PRM` is written with. */
extern const char* const kNewReleaseStatus;

/* The release folder of a release of `product` at `version` of `kind`
 * created from `base` (nullptr for the initial development): the base
 * documents with every heading change id stripped, and a new `PRM`
 * (`prmName`, default `<product>.prm.tomspecs.yaml`) with its release part
 * (`line` default `<major>.x`, status `planned`, base the base's version),
 * the base's providers, its dependency changes not yet finished (an entry the
 * new release needs loses `spec.neededBy.release`) and its synchronization
 * points not yet reached; with a `date`, its first revision entry
 * (`RVENT-REVS-1`; `author` default kReleaseFolderAuthor) when the model's
 * release document has a revision history. `releases` are the product's
 * other releases: the version is refused when one has it, and a release that
 * is not an emergency when one is in work on its line already. Throws
 * SpecReleaseFolderRefusal; the checks run in the order of
 * SpecReleaseFolderRefusalCode, the first that fails refuses. */
SpecReleaseFolder createReleaseFolder(
    const SpecModel& model, const std::string& product,
    const std::string& version, const std::string& kind,
    const SpecOptStr& line = {}, const SpecReleaseFolderBase* base = nullptr,
    const std::vector<SpecRelease>& releases = {},
    const SpecOptStr& prmName = {}, const SpecSchemaResolver* schemas = nullptr,
    const SpecOptStr& date = {}, const SpecOptStr& author = {});

/* Compares two semantic versions by precedence (Semantic Versioning, item
 * 11): major, minor and patch numerically, then a pre-release below the same
 * version without; the build part is ignored; numbers are compared by their
 * digits. Negative when `a` is below `b`, 0 when equal, positive when
 * above. */
int compareReleaseVersions(const std::string& a, const std::string& b);

/* Which part of `base`'s `major.minor.patch` rises to `version`: `major`
 * (minor and patch 0), `minor` (same major, patch 0), `patch` (same major and
 * minor), or nullopt when none does in that form. */
SpecOptStr releaseVersionBump(const std::string& base,
                              const std::string& version);

} // namespace som

#endif // SPEC_RELEASE_FOLDER_HPP
