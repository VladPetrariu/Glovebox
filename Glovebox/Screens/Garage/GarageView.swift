import SwiftData
import SwiftUI

struct GarageView: View {
    let ownerEmail: String

    @Environment(Session.self) private var session
    @Environment(\.modelContext) private var context
    @Query private var cars: [Car]
    @State private var path = NavigationPath()
    @State private var showingAddCar = false

    init(ownerEmail: String) {
        self.ownerEmail = ownerEmail
        _cars = Query(filter: #Predicate<Car> { $0.ownerEmail == ownerEmail }, sort: \Car.createdAt, order: .reverse)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if cars.isEmpty {
                    emptyState
                } else {
                    LazyVStack(spacing: 14) {
                        ForEach(cars) { car in
                            NavigationLink(value: car) { CarCard(car: car) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
            .background(Theme.background)
            .navigationTitle("Garage")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { accountMenu }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAddCar = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add a car")
                }
            }
            .navigationDestination(for: Car.self) { CarDetailView(car: $0) }
            .fullScreenCover(isPresented: $showingAddCar) {
                AddCarFlow(ownerEmail: ownerEmail) { car in
                    showingAddCar = false
                    path.append(car)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Image(systemName: "car.side.fill")
                .font(.system(size: 52))
                .foregroundStyle(Color.accentColor)
                .frame(width: 120, height: 120)
                .background(Color.accentColor.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            Text(session.currentName.isEmpty ? "Add your first car" : "Hi \(session.currentName), add your first car")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text("Answer a few quick questions and Glovebox builds a maintenance plan for your car, using public recall and owner-complaint data for that exact model.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(spacing: 12) {
                Button("Add a car") { showingAddCar = true }
                    .buttonStyle(.primaryPill)
                Button("Try a sample car") {
                    let car = SampleData.addCivic(ownerEmail: ownerEmail, to: context)
                    path.append(car)
                }
                .buttonStyle(.softPill)
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 28)
        .padding(.top, 48)
    }

    private var accountMenu: some View {
        Menu {
            Section(session.currentName.isEmpty ? ownerEmail : "\(session.currentName) · \(ownerEmail)") {
                Button(role: .destructive) {
                    session.signOut()
                } label: {
                    Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
        } label: {
            Image(systemName: "person.crop.circle")
        }
        .accessibilityLabel("Account")
    }
}

/// One car in the garage, with what's next and anything that needs attention.
struct CarCard: View {
    let car: Car

    var body: some View {
        let insights = car.insights
        let plan = car.plan(insights: insights)
        let overdue = plan.filter { $0.status == .overdue }.count
        let dueSoon = plan.filter { $0.status == .dueSoon }.count
        let recalls = car.openRecalls(in: insights).count
        let next = plan.first

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                IconTile(symbol: car.fuel == .electric ? "bolt.car.fill" : "car.side.fill", size: 50)
                VStack(alignment: .leading, spacing: 3) {
                    Text(car.nickname.isEmpty ? car.title : car.nickname)
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                    Text(car.nickname.isEmpty
                         ? "\(car.odometer.formatted()) \(car.unit.symbol)"
                         : "\(car.title) · \(car.odometer.formatted()) \(car.unit.symbol)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }

            if let next {
                Divider()
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Next up").font(.caption).foregroundStyle(.secondary)
                        Text(next.task.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    }
                    Spacer()
                    Text(next.dueText(for: car.spec))
                        .font(.subheadline)
                        .foregroundStyle(next.status.color)
                        .multilineTextAlignment(.trailing)
                }
            }

            if overdue + dueSoon + recalls > 0 {
                HStack(spacing: 8) {
                    if overdue > 0 { StatusPill(text: "\(overdue) overdue", color: .red) }
                    if dueSoon > 0 { StatusPill(text: "\(dueSoon) due soon", color: .orange) }
                    if recalls > 0 { StatusPill(text: recalls == 1 ? "1 open recall" : "\(recalls) open recalls", color: .red) }
                }
            }
        }
        .card()
        .contentShape(Rectangle())
    }
}
