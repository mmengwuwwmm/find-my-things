import SwiftUI

struct ContentView: View {
    @State private var showingSearch = false
    @State private var searchQuery = ""
    
    // UI Helpers based on HTML classes
    let headlineFont = Font.system(size: 24, weight: .light, design: .serif)
    let bodyFont = Font.system(size: 16, weight: .regular, design: .default)
    
    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Theme.bgSerene.ignoresSafeArea()
                
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 32) {
                        
                        // Header
                        HStack {
                            Button(action: {}) {
                                Image(systemName: "line.3.horizontal")
                                    .font(.system(size: 24, weight: .light))
                                    .foregroundColor(Theme.warmGrey)
                            }
                            
                            Spacer()
                            
                            Text("The Curator")
                                .font(.system(size: 24, weight: .light, design: .serif))
                                .italic()
                                .foregroundColor(Theme.textMain)
                            
                            Spacer()
                            
                            Circle()
                                .stroke(Theme.lightGrey, lineWidth: 1)
                                .frame(width: 40, height: 40)
                                .background(
                                    AsyncImage(url: URL(string: "https://lh3.googleusercontent.com/aida-public/AB6AXuCu2f8Y3RhrluoEY1Po7YvFE2GfCZwBDQ1bhdeJvrzh6_HuaZBS-pNFH7wTF7U-jyOoHbf0BDewKu1pPZb2CdCCNwuwWYZRiLOTl8tnvir4ht2xj6O1LYMkYulY1qbgny4nOgPpbbEB4-12r4pN2bHU6cWNyPY-Jgiq5ykZvIJBLdtPc3UvRZg8q9Wmta9PTU59QDozLIR11sNPPRluTr74Wfd0nXupDUwWHNtCzyXkjhAe-6pSepzNgr1nlL8YM-GFXidYcK649MCa")) { image in
                                        image.resizable().scaledToFill()
                                    } placeholder: {
                                        Image(systemName: "person.crop.circle.fill").resizable().foregroundColor(Theme.mutedLavender)
                                    }
                                )
                                .clipShape(Circle())
                        }
                        .padding(.top, 16)
                        .padding(.horizontal, 32)
                        
                        // Greeting
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Good Morning,")
                                .font(.system(size: 48, weight: .light, design: .serif))
                                .foregroundColor(Theme.textMain)
                            
                            Text("1,248 Items Organized")
                                .font(.system(size: 14, weight: .light))
                                .tracking(2.0) // .tracking-widest
                                .foregroundColor(Theme.warmGrey)
                                .textCase(.uppercase)
                        }
                        .padding(.horizontal, 32)
                        
                        // Search Bar
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(Theme.warmGrey.opacity(0.5))
                            
                            TextField("Where is my...", text: $searchQuery)
                                .font(.system(size: 18, weight: .light))
                                .foregroundColor(Theme.textMain)
                                .tint(Theme.mutedLavender)
                                .onSubmit {
                                    showingSearch = true
                                }
                        }
                        .padding(.vertical, 12)
                        .padding(.bottom, 8)
                        .overlay(
                            Rectangle()
                                .frame(height: 1)
                                .foregroundColor(Theme.lightGrey),
                            alignment: .bottom
                        )
                        .padding(.horizontal, 32)
                        .navigationDestination(isPresented: $showingSearch) {
                            SearchStrategyView() // Direct mapping from Search field to Chat strategy
                        }
                        
                        // Scanning Options
                        HStack(spacing: 16) {
                            NavigationLink(destination: BackgroundScanView()) {
                                VStack(spacing: 16) {
                                    Circle()
                                        .fill(Theme.lavenderTint)
                                        .frame(width: 64, height: 64)
                                        .overlay(
                                            Image(systemName: "camera.fill")
                                                .font(.system(size: 24, weight: .light))
                                                .foregroundColor(Theme.mutedLavender)
                                        )
                                    
                                    VStack(spacing: 4) {
                                        Text("Background Scan")
                                            .font(.system(size: 20, weight: .light, design: .serif))
                                            .foregroundColor(Theme.textMain)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                        Text("AI Analysis")
                                            .font(.system(size: 10, weight: .light))
                                            .tracking(2.0)
                                            .foregroundColor(Theme.textSoft)
                                            .textCase(.uppercase)
                                            .lineLimit(1)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 28)
                                .background(Theme.surfaceSerene)
                                .cornerRadius(32) // .rounded-[2rem]
                                .overlay(
                                    RoundedRectangle(cornerRadius: 32)
                                        .stroke(Theme.lightGrey, lineWidth: 1)
                                )
                            }
                            
                            NavigationLink(destination: LiveSearchView()) {
                                VStack(spacing: 16) {
                                    Circle()
                                        .fill(Theme.lavenderTint)
                                        .frame(width: 64, height: 64)
                                        .overlay(
                                            Image(systemName: "arkit")
                                                .font(.system(size: 24, weight: .light))
                                                .foregroundColor(Theme.mutedLavender)
                                        )
                                    
                                    VStack(spacing: 4) {
                                        Text("Live Search")
                                            .font(.system(size: 20, weight: .light, design: .serif))
                                            .foregroundColor(Theme.textMain)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                        Text("Precise Detection")
                                            .font(.system(size: 10, weight: .light))
                                            .tracking(2.0)
                                            .foregroundColor(Theme.textSoft)
                                            .textCase(.uppercase)
                                            .lineLimit(1)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 28)
                                .background(Theme.surfaceSerene)
                                .cornerRadius(32)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 32)
                                        .stroke(Theme.lightGrey, lineWidth: 1)
                                )
                            }
                        }
                        .padding(.horizontal, 32)
                        
                        // Recent Activity
                        NavigationLink(destination: BackgroundScanView()) {
                            HStack(spacing: 16) {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack(spacing: 8) {
                                        Circle()
                                            .fill(Theme.mutedLavender)
                                            .frame(width: 8, height: 8)
                                        Text("Recent Activity")
                                            .font(.system(size: 10, weight: .regular))
                                            .tracking(3.0)
                                            .foregroundColor(Theme.textSoft)
                                            .textCase(.uppercase)
                                    }
                                    
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Last scanned: Kitchen")
                                            .font(.system(size: 20, weight: .light, design: .serif))
                                            .foregroundColor(Theme.textMain)
                                        Text("2 hours ago • 14 items detected")
                                            .font(.system(size: 12, weight: .light))
                                            .foregroundColor(Theme.textSoft)
                                    }
                                }
                                
                                Spacer()
                                
                                // Face pile placeholder
                                HStack(spacing: -12) {
                                    ZStack {
                                        Circle().fill(Theme.lightGrey).frame(width: 48, height: 48)
                                        AsyncImage(url: URL(string: "https://lh3.googleusercontent.com/aida-public/AB6AXuAwO6sdBuHfKGDXUPXGYugJk8K7emx7TcAZgCeNCSJ8CZiNu0t_wx7cnvbzxin2A3F6FF9yaNqRXcrdrasfDK_wGtIBvYSPbAlSWSXm1LBG5chAQe9LF5i3Uti2VidZ30dOcLVAQK_q2jcfxOD-t1vGIQjgJbddoE3U3eHrINi5WUzM_HaJj_CZ8JPhVzw9aK0T3nlmAVcOWieCN38wqGMtG_0sJ18cOmWokH4jQ9oenYKVzRCPMZM3uDHPP--AbnV4XTwvt8as6Epx")) { image in
                                            image.resizable().scaledToFill()
                                        } placeholder: {
                                            Image(systemName: "camera.macro").foregroundColor(Theme.warmGrey)
                                        }
                                        .clipShape(Circle())
                                    }
                                    .overlay(Circle().stroke(Theme.bgSerene, lineWidth: 4))
                                    
                                    ZStack {
                                        Circle().fill(Theme.lightGrey).frame(width: 48, height: 48)
                                        AsyncImage(url: URL(string: "https://lh3.googleusercontent.com/aida-public/AB6AXuA-S0Ij9OfEjhAEQwsbKhndPImdLeuT14jIy-K_fYbTOfxiWkMHeP5ns9HnxDEsJsXYFyk3SojQYFoIjtJK8tOVT84MVdfWJXLpy5kRX67gxiwXkMBECJTIou3mOcHlUuIMb3mT0exmKOohg6nLQ4BO7fm8wrxIf8PXJPwq-wSigPLF2t7Z_wZIAPfCVkV5iyZj52ZejTTzUf0J6_yQ7Wb_zcgpxRJWn7yAb2iGo0gaf41cG3CQH21YWjiMDQaNRwkuzaFfYDgzGdSQ")) { image in
                                            image.resizable().scaledToFill()
                                        } placeholder: {
                                            Image(systemName: "photo").foregroundColor(Theme.warmGrey)
                                        }
                                        .clipShape(Circle())
                                    }
                                    .overlay(Circle().stroke(Theme.bgSerene, lineWidth: 4))
                                    
                                    ZStack {
                                        Circle().fill(Theme.lavenderTint).frame(width: 48, height: 48)
                                        Text("+12").font(.system(size: 12, weight: .light)).foregroundColor(Theme.mutedLavender)
                                    }
                                    .overlay(Circle().stroke(Theme.bgSerene, lineWidth: 4))
                                }
                            }
                            .padding(24)
                            .background(Theme.surfaceSerene.opacity(0.5))
                            .cornerRadius(32)
                            .overlay(
                                RoundedRectangle(cornerRadius: 32)
                                    .stroke(Color.clear, lineWidth: 1) // Transparent to mimic hover border
                            )
                            .padding(.horizontal, 32)
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        // Recent Spaces
                        VStack(spacing: 24) {
                            HStack(alignment: .lastTextBaseline) {
                                Text("Recent Spaces")
                                    .font(.system(size: 32, weight: .light, design: .serif))
                                    .foregroundColor(Theme.textMain)
                                Spacer()
                                Text("View All")
                                    .font(.system(size: 12, weight: .regular))
                                    .tracking(2.0)
                                    .foregroundColor(Theme.mutedLavender)
                                    .textCase(.uppercase)
                                    .underline(color: Theme.mutedLavender)
                                    // Underline offset isn't native, mimicking with padding
                            }
                            .padding(.horizontal, 32)
                            
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 32) {
                                    Spacer().frame(width: 0) // Start padding
                                    SpaceCard(title: "Living Room", count: "86 ITEMS TRACKED", imageUrl: "https://lh3.googleusercontent.com/aida-public/AB6AXuAGdff4Yk1aPw9w5wjJvPrv_KcuwzK2s1bS6H4gXWNKHx31vHBwFRYhxPw65UcIV1KmfX4wLEVnMlidA3vvkifMXisett5QtMCr_zji8oIOsZrt7L6oRjR0BSqCY9rkTRpzqFGxRtSbfCkGVZmyK37k05PFdi0NLOXxNVH685Lr1jDosHa9vyoVNJC45AJiiQM8rnQ3-jkTQs6zgM4WBe1soNFtyVDXRV3cJEiuC-CAHaoYoQ3Bp0td2-eGLalnfkViDa77WtaC6yry")
                                    SpaceCard(title: "Garage", count: "312 ITEMS TRACKED", imageUrl: "https://lh3.googleusercontent.com/aida-public/AB6AXuBTLZtKyWbte28YYH14Wjlg9pMxbsXnnqCwnoqshGaJpaEyQx5G3oFdh75E1w85LqB65MaYAlg8SmT2svQALjUoQSUEX_2o5xpTHJLkq521a2V7tweTvirki5rSlNqrtGzP4a-hMx13Kr1pSiMtJe1Y66hS71lTY-A5w8_PBvze7G7Nx_CM-3za2TuYfqrCi5Gzl-f77rsSN9VtgKBti73xo_w5vPsdDByukWMvDzLvYlmwQuyOBa9T4njyI8iMEowih8s4ub5alb1a")
                                    SpaceCard(title: "Attic", count: "54 ITEMS TRACKED", imageUrl: "https://lh3.googleusercontent.com/aida-public/AB6AXuAKyELdHFOzA6umb7UOwIVg_jTSeOiqMsHeaOG73kT2rskiSrtEiCBGQ7UCfOz1d0zM-Ma0-02pcz5bnWtAIS2_vHhowae9l6eCOD18pYzYWAvuAIt3q6UQ8FPWh0juwsQJ5j9UgV0yduxO_hc0bo97xR8Viu5PfrTvSb6tEEK4e4VPN9_vy6CzzV-EM6PI2griilqMj4xKusVOmc12Wy3HznJziknvZvqrnr3Iy9yEaaJXzF48zvnJlAmuwlzVCCSirdYmq8ifloRu")
                                    Spacer().frame(width: 0) // End padding
                                }
                            }
                        }
                        
                        // Bottom Stats
                        HStack(spacing: 32) {
                            VStack(alignment: .leading, spacing: 16) {
                                Text("Storage Capacity")
                                    .font(.system(size: 10, weight: .light))
                                    .tracking(3.0)
                                    .foregroundColor(Theme.textSoft)
                                    .textCase(.uppercase)
                                
                                HStack(alignment: .lastTextBaseline, spacing: 8) {
                                    Text("62%")
                                        .font(.system(size: 36, weight: .regular, design: .serif))
                                        .foregroundColor(Theme.textMain)
                                    Text("Full")
                                        .font(.system(size: 12, weight: .light))
                                        .italic()
                                        .foregroundColor(Theme.textSoft)
                                }
                            }
                            .padding(32)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.surfaceSerene)
                            .cornerRadius(32)
                            .overlay(RoundedRectangle(cornerRadius: 32).stroke(Theme.lightGrey, lineWidth: 1))
                            
                            VStack(alignment: .leading, spacing: 16) {
                                Text("AI Suggestions")
                                    .font(.system(size: 10, weight: .light))
                                    .tracking(3.0)
                                    .foregroundColor(Theme.textSoft)
                                    .textCase(.uppercase)
                                
                                HStack(alignment: .lastTextBaseline, spacing: 8) {
                                    Text("12")
                                        .font(.system(size: 36, weight: .regular, design: .serif))
                                        .foregroundColor(Theme.textMain)
                                    Text("New")
                                        .font(.system(size: 12, weight: .light))
                                        .italic()
                                        .foregroundColor(Theme.mutedLavender)
                                }
                            }
                            .padding(32)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.surfaceSerene)
                            .cornerRadius(32)
                            .overlay(RoundedRectangle(cornerRadius: 32).stroke(Theme.lightGrey, lineWidth: 1))
                        }
                        .padding(.horizontal, 32)
                        
                        Spacer().frame(height: 120) // Bottom Nav Padding
                    }
                }
                
                // Floating Bottom Nav
                HStack {
                    Spacer()
                    Image(systemName: "house.fill")
                        .foregroundColor(Theme.mutedLavender)
                        .padding(12)
                        .background(Theme.lavenderTint)
                        .clipShape(Circle())
                    Spacer()
                    Image(systemName: "camera")
                        .foregroundColor(Theme.warmGrey)
                        .padding(12)
                    Spacer()
                    NavigationLink(destination: MemoEntryView()) {
                        Image(systemName: "plus")
                            .foregroundColor(Theme.warmGrey)
                            .padding(12)
                    }
                    Spacer()
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(Theme.warmGrey)
                        .padding(12)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .background(.regularMaterial) // Glass effect
                .cornerRadius(40)
                .overlay(RoundedRectangle(cornerRadius: 40).stroke(Theme.lightGrey, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.05), radius: 20, x: 0, y: 10)
                .padding(.horizontal, 40)
                .padding(.bottom, 32)
            }
        }
    }
}

struct SpaceCard: View {
    let title: String
    let count: String
    let imageUrl: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ZStack {
                Rectangle()
                    .fill(Theme.lightGrey)
                    .aspectRatio(3/4, contentMode: .fit)
                    .cornerRadius(32)
                
                AsyncImage(url: URL(string: imageUrl)) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
                        Image(systemName: "photo")
                            .foregroundColor(Theme.warmGrey)
                    @unknown default:
                        EmptyView()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 32))
                
                VStack {
                    Spacer()
                    LinearGradient(colors: [Color.black.opacity(0.4), .clear], startPoint: .bottom, endPoint: .top)
                        .frame(height: 80)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 32))
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 20, weight: .light, design: .serif))
                    .foregroundColor(Theme.textMain)
                Text(count)
                    .font(.system(size: 12, weight: .light))
                    .tracking(1.0)
                    .foregroundColor(Theme.textSoft)
            }
        }
        .frame(width: 200)
    }
}

#Preview {
    ContentView()
}
