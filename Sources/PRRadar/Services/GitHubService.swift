import Foundation

enum GitHubServiceError: LocalizedError {
    case invalidResponse
    case httpError(Int, String)
    case graphQLError(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Risposta non valida da GitHub."
        case .httpError(let code, let message):
            if code == 401 {
                return "Token GitHub non valido o scaduto (401)."
            }
            if code == 403 {
                return "Accesso negato (403). Verifica permessi o autorizzazione SAML SSO."
            }
            return "Errore HTTP \(code): \(message)"
        case .graphQLError(let message):
            return "Errore GitHub: \(message)"
        }
    }
}

struct GitHubFetchResult: Sendable {
    let viewerLogin: String
    let pullRequests: [PullRequest]
}

final class GitHubService: Sendable {
    private let endpoint = URL(string: "https://api.github.com/graphql")!

    private static let prFieldsFragment = """
    id
    number
    title
    url
    isDraft
    createdAt
    updatedAt
    additions
    deletions
    changedFiles
    repository {
      name
      nameWithOwner
    }
    author {
      login
      __typename
    }
    reviewRequests(first: 20) {
      nodes {
        requestedReviewer {
          ... on User {
            login
          }
        }
      }
    }
    latestOpinionatedReviews(first: 20) {
      nodes {
        state
        author {
          login
        }
      }
    }
    commits(last: 1) {
      nodes {
        commit {
          oid
          statusCheckRollup {
            state
          }
        }
      }
    }
    """

    private static var searchQueryDocument: String {
        """
        query FetchOpenPRs($searchQuery: String!) {
          viewer {
            login
          }
          search(query: $searchQuery, type: ISSUE, first: 50) {
            nodes {
              ... on PullRequest {
                \(prFieldsFragment)
              }
            }
          }
        }
        """
    }

    private static var repoQueryDocument: String {
        """
        query FetchRepoOpenPRs($owner: String!, $name: String!) {
          viewer {
            login
          }
          repository(owner: $owner, name: $name) {
            pullRequests(states: OPEN, first: 50, orderBy: {field: UPDATED_AT, direction: DESC}) {
              nodes {
                \(prFieldsFragment)
              }
            }
          }
        }
        """
    }

    func fetchOpenPullRequests(
        token: String,
        organization: String,
        reposFilter: [String],
        ignoreDrafts: Bool,
        ignoreBots: Bool,
        ignoredAuthors: Set<String>
    ) async throws -> GitHubFetchResult {
        let trimmedOrg = organization.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedRepos: [(owner: String, name: String)] = reposFilter.compactMap { raw in
            let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { return nil }
            if cleaned.contains("/") {
                let parts = cleaned.split(separator: "/", maxSplits: 1).map(String.init)
                guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
                return (parts[0], parts[1])
            } else if !trimmedOrg.isEmpty {
                return (trimmedOrg, cleaned)
            }
            return nil
        }

        // Prefer direct repository queries when specific repos are configured:
        // zero search-index lag and explicit SAML SSO / permission errors.
        if !resolvedRepos.isEmpty {
            return try await fetchByRepositories(
                token: token,
                repos: resolvedRepos,
                ignoreDrafts: ignoreDrafts,
                ignoreBots: ignoreBots,
                ignoredAuthors: ignoredAuthors
            )
        }

        return try await fetchBySearch(
            token: token,
            organization: trimmedOrg,
            ignoreDrafts: ignoreDrafts,
            ignoreBots: ignoreBots,
            ignoredAuthors: ignoredAuthors
        )
    }

    private func fetchByRepositories(
        token: String,
        repos: [(owner: String, name: String)],
        ignoreDrafts: Bool,
        ignoreBots: Bool,
        ignoredAuthors: Set<String>
    ) async throws -> GitHubFetchResult {
        var viewerLogin = ""
        var combined: [PullRequest] = []

        for repo in repos {
            let response: RepoGraphQLResponse = try await executeGraphQL(
                token: token,
                query: Self.repoQueryDocument,
                variables: ["owner": repo.owner, "name": repo.name]
            )

            if let firstError = response.errors?.first {
                throw GitHubServiceError.graphQLError(firstError.message)
            }

            guard let data = response.data else {
                throw GitHubServiceError.invalidResponse
            }

            viewerLogin = data.viewer.login
            guard let repository = data.repository else {
                throw GitHubServiceError.graphQLError(
                    "Repository '\(repo.owner)/\(repo.name)' non trovato o non accessibile. Verifica nome e autorizzazione SAML SSO del token."
                )
            }

            let mapped = mapNodes(
                repository.pullRequests.nodes,
                viewerLogin: viewerLogin,
                ignoreDrafts: ignoreDrafts,
                ignoreBots: ignoreBots,
                ignoredAuthors: ignoredAuthors
            )
            combined.append(contentsOf: mapped)
        }

        return GitHubFetchResult(viewerLogin: viewerLogin, pullRequests: combined)
    }

    private func fetchBySearch(
        token: String,
        organization: String,
        ignoreDrafts: Bool,
        ignoreBots: Bool,
        ignoredAuthors: Set<String>
    ) async throws -> GitHubFetchResult {
        var parts = ["is:pr", "is:open", "sort:updated-desc"]
        if ignoreDrafts {
            parts.append("draft:false")
        }
        if !organization.isEmpty {
            parts.append("org:\(organization)")
        } else {
            parts.append("involves:@me")
        }

        let response: SearchGraphQLResponse = try await executeGraphQL(
            token: token,
            query: Self.searchQueryDocument,
            variables: ["searchQuery": parts.joined(separator: " ")]
        )

        if let firstError = response.errors?.first {
            throw GitHubServiceError.graphQLError(firstError.message)
        }

        guard let data = response.data else {
            throw GitHubServiceError.invalidResponse
        }

        let viewerLogin = data.viewer.login
        let prs = mapNodes(
            data.search.nodes,
            viewerLogin: viewerLogin,
            ignoreDrafts: ignoreDrafts,
            ignoreBots: ignoreBots,
            ignoredAuthors: ignoredAuthors
        )

        return GitHubFetchResult(viewerLogin: viewerLogin, pullRequests: prs)
    }

    private func executeGraphQL<T: Decodable>(
        token: String,
        query: String,
        variables: [String: String]
    ) async throws -> T {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("PRRadar/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20

        let payload = GraphQLRequest(query: query, variables: variables)
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw GitHubServiceError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw GitHubServiceError.httpError(httpResponse.statusCode, body)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: data)
    }

    private func mapNodes(
        _ nodes: [PRNodeDTO?],
        viewerLogin: String,
        ignoreDrafts: Bool,
        ignoreBots: Bool,
        ignoredAuthors: Set<String>
    ) -> [PullRequest] {
        nodes.compactMap { node -> PullRequest? in
            guard let node,
                  let id = node.id,
                  let number = node.number,
                  let title = node.title,
                  let urlString = node.url,
                  let url = URL(string: urlString),
                  let repo = node.repository,
                  let createdAt = node.createdAt,
                  let updatedAt = node.updatedAt
            else {
                return nil
            }

            let isDraft = node.isDraft ?? false
            if ignoreDrafts && isDraft {
                return nil
            }

            let authorLogin = node.author?.login ?? "unknown"
            if ignoredAuthors.contains(authorLogin.lowercased()) {
                return nil
            }
            let isBot = (node.author?.typeName == "Bot")
                || authorLogin.lowercased().hasSuffix("[bot]")
                || authorLogin.lowercased() == "dependabot"
                || authorLogin.lowercased() == "renovate"

            if ignoreBots && isBot {
                return nil
            }

            let reviews = node.latestOpinionatedReviews?.nodes ?? []
            let approvalsCount = reviews.filter { $0.state == "APPROVED" }.count
            let changesRequestedCount = reviews.filter { $0.state == "CHANGES_REQUESTED" }.count
            let viewerReviews = reviews.filter {
                $0.author?.login.caseInsensitiveCompare(viewerLogin) == .orderedSame
            }
            let hasViewerApproved = viewerReviews.contains { $0.state == "APPROVED" }
            let hasViewerRequestedChanges = viewerReviews.contains { $0.state == "CHANGES_REQUESTED" }
            let hasViewerReviewed = !viewerReviews.isEmpty

            let requestedUsers = node.reviewRequests?.nodes.compactMap { $0.requestedReviewer?.login } ?? []
            let isViewerRequested = requestedUsers.contains {
                $0.caseInsensitiveCompare(viewerLogin) == .orderedSame
            }

            let isViewerAuthor = authorLogin.caseInsensitiveCompare(viewerLogin) == .orderedSame
            let lastCommit = node.commits?.nodes.last?.commit
            let headCommitOid = lastCommit?.oid ?? ""
            let ciRaw = lastCommit?.statusCheckRollup?.state

            return PullRequest(
                id: id,
                number: number,
                title: title,
                url: url,
                repositoryName: repo.name,
                repositoryFullName: repo.nameWithOwner,
                authorLogin: authorLogin,
                isBotAuthor: isBot,
                isDraft: isDraft,
                createdAt: createdAt,
                updatedAt: updatedAt,
                additions: node.additions ?? 0,
                deletions: node.deletions ?? 0,
                changedFiles: node.changedFiles ?? 0,
                approvalsCount: approvalsCount,
                changesRequestedCount: changesRequestedCount,
                hasViewerApproved: hasViewerApproved,
                hasViewerReviewed: hasViewerReviewed,
                hasViewerRequestedChanges: hasViewerRequestedChanges,
                isViewerRequested: isViewerRequested,
                isViewerAuthor: isViewerAuthor,
                headCommitOid: headCommitOid,
                ciStatus: CIStatus(raw: ciRaw)
            )
        }
    }
}

// MARK: - GraphQL DTOs

private struct GraphQLRequest: Encodable {
    let query: String
    let variables: [String: String]
}

private struct GraphQLErrorItem: Decodable {
    let message: String
}

private struct SearchGraphQLResponse: Decodable {
    let data: SearchGraphQLData?
    let errors: [GraphQLErrorItem]?
}

private struct SearchGraphQLData: Decodable {
    let viewer: ViewerDTO
    let search: SearchDTO
}

private struct RepoGraphQLResponse: Decodable {
    let data: RepoGraphQLData?
    let errors: [GraphQLErrorItem]?
}

private struct RepoGraphQLData: Decodable {
    let viewer: ViewerDTO
    let repository: RepositoryPRsDTO?
}

private struct RepositoryPRsDTO: Decodable {
    let pullRequests: PRConnectionDTO
}

private struct PRConnectionDTO: Decodable {
    let nodes: [PRNodeDTO?]
}

private struct ViewerDTO: Decodable {
    let login: String
}

private struct SearchDTO: Decodable {
    let nodes: [PRNodeDTO?]
}

private struct PRNodeDTO: Decodable {
    let id: String?
    let number: Int?
    let title: String?
    let url: String?
    let isDraft: Bool?
    let createdAt: Date?
    let updatedAt: Date?
    let additions: Int?
    let deletions: Int?
    let changedFiles: Int?
    let repository: RepoDTO?
    let author: AuthorDTO?
    let reviewRequests: ReviewRequestsDTO?
    let latestOpinionatedReviews: ReviewsDTO?
    let commits: CommitsDTO?
}

private struct RepoDTO: Decodable {
    let name: String
    let nameWithOwner: String
}

private struct AuthorDTO: Decodable {
    let login: String
    let typeName: String?

    enum CodingKeys: String, CodingKey {
        case login
        case typeName = "__typename"
    }
}

private struct ReviewRequestsDTO: Decodable {
    let nodes: [ReviewRequestNodeDTO]
}

private struct ReviewRequestNodeDTO: Decodable {
    let requestedReviewer: RequestedReviewerDTO?
}

private struct RequestedReviewerDTO: Decodable {
    let login: String?
}

private struct ReviewsDTO: Decodable {
    let nodes: [ReviewNodeDTO]
}

private struct ReviewNodeDTO: Decodable {
    let state: String
    let author: ReviewAuthorDTO?
}

private struct ReviewAuthorDTO: Decodable {
    let login: String
}

private struct CommitsDTO: Decodable {
    let nodes: [CommitNodeDTO]
}

private struct CommitNodeDTO: Decodable {
    let commit: CommitDetailDTO
}

private struct CommitDetailDTO: Decodable {
    let oid: String?
    let statusCheckRollup: StatusCheckRollupDTO?
}

private struct StatusCheckRollupDTO: Decodable {
    let state: String
}
